"""Frame-level quantitative scoring. Application assertions are never imported."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import csv
import gzip
import io
import json
from pathlib import Path
import subprocess
import tempfile
import zipfile

import numpy as np

import acoustic
import calibration


def chord_cases():
    # Playable shapes: bass on string 6, third on 3. Avoid indexing chords by filename.
    for midi in (40, 41, 43, 45, 47, 48):
        for quality, offsets in (("major", (0, 7, 12, 16, 19, 24)),
                                 ("minor", (0, 7, 12, 15, 19, 24)),
                                 ("power", (0, 7, 12)), ("single", (0,))):
            for variant in (0, 1):
                y = np.zeros(3 * 44100, dtype="<f4")
                for i, step in enumerate(offsets):
                    detune = (i - 2) * 1.5 if variant else 0
                    x, _, _ = calibration.generate(44100, midi + step, detune, "pluck",
                                                    7610 + midi * 100 + variant * 10 + i)
                    y += np.roll(x, 529 * i) * (0.32 if variant and i == 3 else 1)
                yield f"{quality}-{midi}-{variant}", quality, midi % 12, y
    yield "silence", "negative", None, np.zeros(3 * 44100, dtype="<f4")
    yield "noise", "negative", None, np.random.default_rng(78).normal(0, 0.01, 3 * 44100).astype("<f4")


def quick_chords(probes, output):
    scores = {role: {stage: {} for stage in ("chord", "card")} for role in probes}
    with tempfile.TemporaryDirectory() as tmp, (output / "chords.csv").open("w", newline="") as f:
        path = Path(tmp) / "strum.f32"
        writer = None
        for case, quality, root, samples in chord_cases():
            samples.tofile(path)
            for role, exe in probes.items():
                data = subprocess.check_output([exe, "chord", path, "44100"], text=True)
                rows = list(csv.DictReader(io.StringIO(data)))
                if len(rows) != 30 or not np.allclose([float(r["time"]) for r in rows],
                                                      np.arange(30) / 10 + 0.05):
                    raise ValueError(f"Unexpected chord frame timing: {role}/{case}")
                for r in rows:
                    meta = dict(case=case, release=role, reference_quality=quality, reference_root=root)
                    if writer is None:
                        writer = csv.DictWriter(f, (meta | r).keys())
                        writer.writeheader()
                    writer.writerow(meta | r)
                for stage, groups in scores[role].items():
                    counts = groups.setdefault(quality, Counter())
                    prev = None
                    for r in rows:
                        if not 0.85 <= float(r["time"]) < 2.5:
                            continue
                        name = (r[stage + "_root"], r[stage + "_quality"])
                        counts["frames"] += 1
                        counts["named"] += int(bool(name[0]))
                        counts["exact"] += int(name == (str(root), quality))
                        counts["power"] += int(name[1] == "power")
                        counts["named_pairs"] += int(bool(prev and prev[0] and name[0]))
                        counts["switches"] += int(bool(prev and prev[0] and name[0] and name != prev))
                        prev = name
    return scores


def guitarset(probes, args):
    result = {}
    splits = {"development": {"00", "01", "02", "03"}}
    if args.holdout:
        splits["holdout"] = {"04", "05"}
    with zipfile.ZipFile(args.guitarset / "annotation.zip") as labels, \
            zipfile.ZipFile(args.guitarset / "audio_mono-mic.zip") as audio, \
            ThreadPoolExecutor(args.jobs) as pool:
        names = sorted(Path(n).stem for n in labels.namelist() if n.endswith(".jams"))
        if len(set(names)) != 360 or len(names) != 360:
            raise ValueError("Unexpected GuitarSet inventory")
        for split, players in splits.items():
            clips = [c for c in names if c[:2] in players and c not in acoustic.EXCLUDE]
            result[split] = {}
            for role, exe in probes.items():
                folder = args.output / "guitarset" / split / role
                folder.mkdir(parents=True)

                def one(clip):
                    mode = "pitch" if clip.endswith("_solo") else "chord"
                    data = acoustic.replay(exe, mode, audio.read(clip + "_mic.wav"))
                    with gzip.open(folder / (clip + ".csv.gz"), "wt") as stream:
                        stream.write(data)
                    return clip, json.loads(labels.read(clip + ".jams"))["annotations"], data

                result[split][role] = acoustic.score(pool.map(one, clips))
    return result


def metrics(role, cal, summary):
    """Define separate directional review thresholds, never a composite leaderboard."""
    result = {}

    def add(key, value, tolerance, unit="pp", direction="higher"):
        result[key] = dict(value=value, tolerance=tolerance, unit=unit, better=direction)

    for scenario, group in cal.items():
        prefix = f"calibration/{scenario}/"
        for phase in ("attack", "steady", "decay"):
            for stage in ("raw", "stable", "gauge"):
                stats = group["conditions"][phase][stage]
                key = prefix + f"{phase}/{stage}/"
                n = stats["eligible"]
                allowance = 2 if phase == "steady" else 5
                add(key + "coverage", 100 * stats["fresh"] / n, allowance)
                add(key + "hit_5c", 100 * stats["within"]["5"] / n, allowance)
                if phase == "steady" and scenario in ("sine", "pluck"):
                    add(key + "hit_1c", 100 * stats["within"]["1"] / n, 2)
                    add(key + "rmse", stats["rmse"], 0.1, "cents", "lower")
        pre = group["silent_windows"]["pre"]
        add(prefix + "pre_signal_voiced", 100 * pre["stable_voiced"] / pre["frames"], 2, "pp", "lower")
        timing = group["tracking"]["stable"]
        add(prefix + "acquired", 100 * timing["acquired"] / timing["clips"], 5)
        latency = timing["acquisition_ms_p50_p90"]
        add(prefix + "acquisition_p90", latency[1] if latency else None, 50, "ms", "lower")

    for stage, groups in summary["chords"].get(role, {}).items():
        for q, group in groups.items():
            key = f"synthetic/{stage}/{q}/"
            n = group["frames"]
            if q in ("single", "negative"):
                add(key + "false_names", 100 * group["named"] / n, 2, "pp", "lower")
            else:
                add(key + "exact", 100 * group["exact"] / n, 3)
                if q != "power":
                    add(key + "false_power", 100 * group["power"] / n, 3, "pp", "lower")

    for split, data in summary.get("guitarset", {}).items():
        if role not in data:
            continue
        for block, metric in (("chord", "exact"), ("chord_complete_triads", "exact"),
                              ("pitch", "fresh"), ("pitch", "within_5"), ("pitch", "within_50")):
            x = data[role][block]
            add(f"guitarset/{split}/{block}/{metric}", 100 * x[metric] / x["frames"], 0.5)

    for k, values in summary.get("paired_shift", {}).items():
        release, stage, shift = k.split("/")
        if release == role:
            prefix = f"idmt/{stage}/{shift}/"
            add(prefix + "coverage", 100 * values["valid"] / values["pairs"], 1)
            add(prefix + "hit_1c", 100 * values["within_1c"] / values["pairs"], 1)
            add(prefix + "mae", values["mae"], 0.1, "cents", "lower")
    return result


def compare(baseline, candidate):
    if not baseline or baseline.keys() != candidate.keys():
        raise ValueError("Different metric inventories")
    table = {}
    for key, meta in baseline.items():
        a, b = meta["value"], candidate[key]["value"]
        row = {k: v for k, v in meta.items() if k != "value"}
        delta = b - a if None not in (a, b) else None
        if delta is None:
            regression = a is not None  # loss of a previously measurable quantity
        else:
            loss = delta if row["better"] == "lower" else -delta
            regression = loss > row["tolerance"] + 1e-9
        table[key] = dict(**row, baseline=a, candidate=b, delta=delta, regression=regression)
    return table
