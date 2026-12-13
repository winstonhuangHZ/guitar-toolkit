#!/usr/bin/env python3
"""Compare two committed DSP revisions using the same offline replay probes."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import subprocess
import sys
import tarfile
import tempfile
import zipfile

import numpy as np

SEPTEMBER = "255e1a26846f16a5e9cfaf150d92c0ed575e432e"
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ACOUSTIC = HERE.parent / "acoustic"
PRECISION = HERE.parent / "precision"
sys.path[:0] = [str(ACOUSTIC), str(PRECISION)]
import acoustic
import calibration
from scoring import quick_chords, guitarset, metrics, compare


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args], text=True).strip()


def build(revisions, tmp):
    probes, fft, cache = {}, {}, {}
    env = dict(os.environ, CLANG_MODULE_CACHE_PATH=str(tmp / "cache"))
    for role, rev in revisions.items():
        tree = git("rev-parse", rev + ":Sources/GuitarTunerKit")
        if tree not in cache:
            dest = tmp / role
            dest.mkdir()
            archive = dest / "source.tar"
            subprocess.run(["git", "-C", ROOT, "archive", "--format=tar", "-o", archive,
                            rev, "Sources/GuitarTunerKit"], check=True)
            with tarfile.open(archive) as tar:
                if not all(m.isfile() or m.isdir() for m in tar):
                    raise ValueError("Expected regular files only in Sources/GuitarTunerKit")
                tar.extractall(dest, filter="data")
            print(f"Building {role} {rev[:12]}…", flush=True)
            if rev != SEPTEMBER:
                subprocess.run(["bash", ACOUSTIC / "build.sh", dest, dest / "acoustic"], check=True, env=env)
            subprocess.run(["bash", PRECISION / "build-precision.sh", dest,
                            dest / "precision", "september" if rev == SEPTEMBER else "v0.9.0"],
                           check=True, env=env)
            cache[tree] = dest
        probes[role] = cache[tree]
        if rev != SEPTEMBER:
            fft[role] = acoustic.validate_fft(probes[role] / "acoustic")
    return probes, fft


def verify_inputs(a):
    checksums = {}
    if a.guitarset:
        for filename, expected in acoustic.HASHES.items():
            with (a.guitarset / filename).open("rb") as f:
                actual = hashlib.file_digest(f, "md5").hexdigest()
            if actual != expected:
                raise ValueError(f"Not the unmodified GuitarSet 1.1.0 {filename}")
            checksums[filename] = "md5:" + actual
    if a.idmt:
        # Same digest for the publisher archive and a subset with all required members.
        # The inner digests were checked against the published idmt-sources.csv.
        h = hashlib.sha256()
        with zipfile.ZipFile(a.idmt) as z:
            names = sorted(n for n in z.namelist() if "/dataset1/" in n
                           and n.endswith(".xml") and "Chords" not in n)
            if len(names) != 312:
                raise ValueError("Expected all 312 Dataset 1 single notes")
            for xml in names:
                wav = xml.replace("/annotation/", "/audio/").replace(".xml", ".wav")
                for member in (xml, wav):
                    h.update(member.encode() + b"\0" + hashlib.sha256(z.read(member)).digest())
        if h.hexdigest() != "29de21b54c921399cbcda540c22a51bd26f0e168d0e3223f4752e734462bedf2":
            raise ValueError("IDMT WAV/XML checksums differ from the reference manifest")
        checksums["idmt_312_pairs"] = "sha256:" + h.hexdigest()
    return checksums


def quick_cases():
    # Every preset, each scenario, fractional offsets and both sample rates.
    return [((44100, 48000)[(i + j) % 2], preset, note,
             calibration.OFFSETS[(i + j) % len(calibration.OFFSETS)], scenario)
            for i, (preset, note) in enumerate(calibration.TONES)
            for j, scenario in enumerate(calibration.SCENARIOS)]


def run(a):
    if not __debug__:
        raise ValueError("Do not disable replay data checks with -O/PYTHONOPTIMIZE")
    revisions = {role: git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}")
                 for role, ref in (("baseline", a.baseline), ("candidate", a.candidate))}
    if revisions["candidate"] == SEPTEMBER:
        raise ValueError("September is supported as a pitch baseline, not as candidate")
    if not a.skip_september and revisions["baseline"] != SEPTEMBER:
        revisions["september"] = git("rev-parse", "--verify", SEPTEMBER + "^{commit}")
    if a.cents and (not a.idmt or any(not math.isfinite(c) or not 0 < c <= 100 for c in a.cents)):
        raise ValueError("Use --cents only with --idmt and positive magnitudes <= 100")
    a.output.mkdir(parents=True, exist_ok=False)
    checksums = verify_inputs(a)
    sources = [p for folder in (HERE, ACOUSTIC, PRECISION) for p in folder.iterdir()
               if p.suffix in (".py", ".swift", ".sh")]
    summary = dict(schema=1, started_utc=datetime.now(timezone.utc).isoformat(),
                   revisions=revisions, inputs=checksums, platform=platform.platform(),
                   harness_head=git("rev-parse", "HEAD"), include_holdout=a.holdout,
                   swift=subprocess.check_output(["swiftc", "--version"], text=True).strip(),
                   python=platform.python_version(), numpy=np.__version__,
                   scripts_sha256={str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                                   for p in sorted(sources)},
                   calibration="full" if a.full else "quick")
    if a.idmt:
        summary["shift_magnitudes"] = a.cents or [0.1, 0.5, 1, 2, 5, 7, 10, 25]
    summary["pitch_only"] = [k for k, rev in revisions.items() if rev == SEPTEMBER]
    (a.output / "manifest.json").write_text(json.dumps(summary, indent=2) + "\n")
    with tempfile.TemporaryDirectory() as tmp:
        probes, summary["fft_error_over_peak"] = build(revisions, Path(tmp))
        pitch = {k: v / "precision" for k, v in probes.items()}
        chords = {k: v / "acoustic" for k, v in probes.items() if k not in summary["pitch_only"]}
        cases = calibration.full_cases() if a.full else quick_cases()
        print(f"Scoring {len(cases)} calibrated signals and chord controls…", flush=True)
        cal = calibration.run(a, pitch, cases)
        summary["chords"] = quick_chords(chords, a.output)
        if a.guitarset:
            print("Scoring GuitarSet…", flush=True)
            summary["guitarset"] = guitarset(chords, a)
        if a.idmt:
            print("Scoring IDMT paired shifts…", flush=True)
            import scipy
            summary["scipy"] = scipy.__version__
            subprocess.run([sys.executable, HERE / "paired-shift.py", a.idmt,
                            pitch["baseline"], pitch["candidate"], a.output,
                            "--jobs", str(a.jobs), "--cents", *map(str, summary["shift_magnitudes"]),
                            *(["--september-replay", pitch["september"]] if "september" in pitch else [])],
                           check=True)
            summary["paired_shift"] = json.loads((a.output / "paired-shift.json").read_text())
    results = {k: metrics(k, cal[k], summary) for k in probes}
    def comparison(role):
        subset = {k: results["candidate"][k] for k in results[role]}
        return compare(results[role], subset)
    summary["comparison"] = comparison("baseline")
    if "september" in results:
        summary["historical_comparison"] = comparison("september")
    failures = [s for s, x in summary["comparison"].items() if x["regression"]]
    summary.update(regressions=failures, fail_on_regression=a.gate)
    report = a.output / "summary.json"
    result = json.dumps(summary, indent=2, allow_nan=False) + "\n"
    pending = a.output / ".summary.tmp"
    pending.write_text(result)
    pending.rename(report)
    print(f"{report}: {len(failures)} regressions")
    for s in failures:
        x = summary["comparison"][s]
        old, new = x["baseline"], x["candidate"]
        print(f"  {s}: {old:.5g} → {format(new, '.5g') if new is not None else 'missing'} {x['unit']}")
    return int(a.gate and bool(failures))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline", default="v0.9.0")
    p.add_argument("--candidate", default="HEAD")
    p.add_argument("--skip-september", action="store_true", help="omit supplementary September pitch context")
    p.add_argument("--out", type=Path, dest="output", required=True, help="new results directory")
    p.add_argument("--full", action="store_true", help="all 756 calibration signals instead of 84")
    p.add_argument("--guitarset", type=Path, help="directory with both GuitarSet 1.1.0 ZIPs (players 00–03)")
    p.add_argument("--holdout", action="store_true", help="also score players 04–05 separately")
    p.add_argument("--idmt", type=Path, help="IDMT-SMT-GUITAR_V2.zip for paired pitch shifts")
    p.add_argument("--cents", nargs="+", type=float, help="positive IDMT shift magnitudes, e.g. 7")
    p.add_argument("--jobs", type=int, default=4)
    p.add_argument("--gate", action="store_true", help="exit 1 if a guard is exceeded")
    a = p.parse_args()
    if a.jobs < 1 or (a.holdout and not a.guitarset):
        p.error("--jobs must be positive; --holdout requires --guitarset")
    a.emit_pcm = None
    try:
        return run(a)
    except Exception as exc:
        print(f"Benchmark failed: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
