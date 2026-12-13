#!/usr/bin/env python3
"""Run offline review probes on committed source, without launching either app."""

import argparse
import io
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
CANDIDATE = "8029a10c2b23fdbc11f3f75ec607dadf286897f9"


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path, help="trusted local clone with the candidate commit")
    parser.add_argument("--commit", default=CANDIDATE, help="full SHA of another trusted compatible commit")
    parser.add_argument("--strict", action="store_true", help="exit 1 if any counterexample reproduces")
    parser.add_argument("--skip-midi", action="store_true", help="Swift only, no mido dependency")
    parser.add_argument("--existing", action="store_true", help="include existing portable checks")
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9A-Fa-f]{40}", args.commit):
        parser.error("--commit must be a full SHA")
    if not shutil.which("swiftc"):
        parser.error("Swift 6 must be available on PATH")
    if not args.skip_midi:
        try:
            import mido  # noqa: F401
        except ImportError:
            parser.error("Install mido==1.3.3 in an isolated Python environment or pass --skip-midi")
    return args


def materialize(args, env, work):
    """Read only committed Swift/Python blobs. Do not depend on working-tree state or dist/."""
    git = ["git", "-C", str(args.repo.resolve())]
    paths = ["Sources/GuitarTunerKit"]
    if not args.skip_midi:
        paths.append("Scripts/benchmarks/score_pitch.py")
    if args.existing:
        paths.append("Sources/GuitarTunerChecks")
    manifest = subprocess.check_output(
        git + ["ls-tree", "-r", "-z", args.commit, "--", *paths], env=env, cwd=work
    )
    items = []
    for line in manifest.rstrip(b"\x00").split(b"\x00"):
        metadata, filename = line.decode("utf-8").split("\t", 1)
        mode, kind, sha = metadata.split()
        path = PurePosixPath(filename)
        if kind != "blob" or not mode.startswith("100") or path.is_absolute() or ".." in path.parts:
            raise SystemExit("Unsupported commit entry: " + filename)
        if path.suffix in (".py", ".swift"):
            items.append((sha, work.joinpath(*path.parts)))
    batch = subprocess.check_output(
        git + ["cat-file", "--batch"], env=env, cwd=work,
        input="".join(sha + "\n" for sha, _ in items).encode(),
    )
    stream = io.BytesIO(batch)
    for sha, out in items:
        header = stream.readline().decode().strip().split()
        if len(header) != 3 or header[:2] != [sha, "blob"]:
            raise SystemExit("Required object missing from local repo: " + sha)
        size = int(header[2])
        content = stream.read(size)
        if len(content) != size or stream.read(1) != b"\n":
            raise SystemExit("Corrupt Git object stream")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(content)


def run_probes(args, work):
    for folder in ("home", "cache", "tmp", "bin", "kit"):
        (work / folder).mkdir()
    env = {
        **os.environ,
        "GIT_NO_LAZY_FETCH": "1",
        "GIT_NO_REPLACE_OBJECTS": "1",
        "PYTHONDONTWRITEBYTECODE": "1",
        "HOME": str(work / "home"),
        "XDG_CACHE_HOME": str(work / "cache"),
        "TMPDIR": str(work / "tmp"),
    }
    env.pop("GUITAR_TUNER_TRACE", None)
    materialize(args, env, work)
    darwin = platform.system() == "Darwin"
    library = work / "kit" / ("libGuitarTunerKit.dylib" if darwin else "libGuitarTunerKit.so")
    env["DYLD_LIBRARY_PATH" if darwin else "LD_LIBRARY_PATH"] = str(work / "kit")
    if darwin:
        env["MACOSX_DEPLOYMENT_TARGET"] = "14.0"

    def run(command):
        subprocess.run(command, check=True, env=env, cwd=work)

    def capture(command):
        text = subprocess.check_output(command, env=env, cwd=work).decode("utf-8")
        print(text, end="", flush=True)
        return text

    print("Git revision:", args.commit, flush=True)
    run(["swiftc", "--version"])
    kit = work / "Sources/GuitarTunerKit"
    files = []
    for group in ("Analysis", "Chords", "Practice", "Scales", "Settings"):
        files.extend(sorted((kit / group).glob("*.swift")))
    audio = ("AnalysisPipeline", "AudioInputMode", "AudioSampleRingBuffer",
             "InputLevelProbe", "ToneSynthesizer", "TunerLog")
    files.extend(kit / "Audio" / (name + ".swift") for name in audio)
    common = ["swiftc", "-swift-version", "6", "-module-cache-path", work / "cache"]
    run(common + [
        "-enable-testing", "-whole-module-optimization", "-O", "-module-name", "GuitarTunerKit",
        "-emit-module", "-emit-module-path", work / "kit/GuitarTunerKit.swiftmodule",
        "-emit-library", "-o", library, *files,
    ])
    link = common + ([] if darwin else ["-use-ld=lld"]) + [
        "-I", work / "kit", "-L", work / "kit", "-lGuitarTunerKit",
    ]
    results = {}
    # Retain reproducibility on the historical pinned candidate while reporting
    # the actual live catalogue and assisted counts on repaired revisions.
    if (kit / "Practice/OutputOwnership.swift").exists() and "independentlyFound" in (kit / "Practice/HuntRound.swift").read_text():
        link += ["-D", "REVIEW_DISTINCT_CREDIT"]
    for name in ("ReviewProbes", "PitchAndCatalog", "Reattack"):
        executable = work / "bin" / name
        run(link + ["-O", HERE / (name + ".swift"), "-o", executable])
        results[name] = capture([executable])
    if not args.skip_midi:
        results["midi"] = capture([sys.executable, "-B", HERE / "TempoMap.py", work])
        if len(results["midi"].splitlines()) != 4:
            raise SystemExit("Incomplete MIDI tempo test.")
    if args.existing:
        checks = work / "Sources/GuitarTunerChecks"
        lines = (checks / "main.swift").read_text().splitlines()
        # No production source is edited. Only the scratch test entry point is filtered.
        omit = ("runSpectrumChecks(", "runChordChecks(")
        kept = [line for line in lines if not line.startswith(omit)]
        if len(lines) - len(kept) != 2:
            raise SystemExit("The test entry point changed. Review the two excluded groups.")
        (work / "main.swift").write_text("\n".join(kept) + "\n")
        excluded = {"main.swift", "ChordChecks.swift", "SpectrumChecks.swift"}
        files = sorted(x for x in checks.glob("*.swift") if x.name not in excluded)
        run(link + ["-j", "3", work / "main.swift", *files, "-o", work / "bin/existing"])
        run([work / "bin/existing"])
    return results


def number(text, field):
    match = re.search(r"(?:^|\s)" + re.escape(field) + r"=([+\-0-9.eE]+)", text)
    if not match:
        raise ValueError("Probe did not report " + field)
    return float(match.group(1))


def counterexamples(results):
    a = results["ReviewProbes"]
    b = results["PitchAndCatalog"]
    if number(a, "readings") < 1:
        raise SystemExit("No pipeline output; the stall test was inconclusive.")
    if number(a, "fresh") > 1 or number(a, "shapeAdvances") > 0 or "bendState=measuring" in a:
        yield "one audio block reused as fresh evidence"
    if abs(number(a, "deltaCents")) > 0.1:
        yield "held pitch differs from the median shown before the gate closed"
    if "STARTUP introspection not available" in a:
        raise SystemExit("Startup internals changed; inspect the chroma settings explicitly.")
    if "actual=442.0Hz/23/32768" not in a:
        yield "wrong initial five-string bass / 442 Hz chroma profile"
    if "evaluator=false progression=correct" in a:
        yield "progression accepts contradictory target evidence"
    if number(a, "accuracy") < 1.0:
        yield "no-signal included in the accuracy denominator"
    if "matchingShortcut=true" in a:
        yield "tentative candidate accepted despite missing target evidence"
    if "coldRaw=nil" in b:
        yield "a new low-clarity pitch is accepted while tracking, rejected cold"
    if number(b, "root-only") > 0:
        yield "power voicing without a fifth"
    if any(abs(number(line, "diff")) > 1e-5 for line in results.get("midi", "").splitlines()):
        yield "fast tick-zero MIDI tempo overridden"


def main():
    args = parse_args()
    with tempfile.TemporaryDirectory(prefix="guitar-toolkit-probes-") as scratch:
        results = run_probes(args, Path(scratch))
    issues = list(counterexamples(results))
    print("\nCounterexamples reproduced:", len(issues))
    for issue in issues:
        print(" -", issue)
    print("Counterexamples are NOT passing acceptance tests. Other printed metrics are diagnostic.")
    return 1 if issues and args.strict else 0


if __name__ == "__main__":
    sys.exit(main())
