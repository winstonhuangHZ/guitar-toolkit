"""Replay GuitarSet 1.1.0 with Guitar Toolkit; see adjacent report for conventions."""
import argparse
from bisect import bisect_left
from collections import Counter, defaultdict
import concurrent.futures
import csv
import hashlib
import io
import json
import math
from pathlib import Path
import statistics
import subprocess
import tempfile
import wave
import zipfile

import numpy as np

# Upstream errata: https://github.com/marl/GuitarSet/issues/5 and /4.
EXCLUDE = {"04_BN3-154-E_comp", "04_Jazz1-200-B_comp", "02_Funk2-119-G_comp"}
ROOTS = "C C# D D# E F F# G G# A A# B".split()
# Conservative whitelist: no reduction of altered/extended labels to triads.
QUALITIES = {
    "maj": "major", "min": "minor", "dim": "diminished", "aug": "augmented",
    "sus2": "sus2", "sus4": "sus4", "(1,5)": "power", "maj6": "six",
    "min6": "minorSix", "7": "dominantSeventh", "maj7": "majorSeventh",
    "min7": "minorSeventh", "hdim7": "halfDiminished", "maj(2)": "addNine",
    "maj(9)": "addNine", "minmaj7": "minorMajorSeventh", "9": "ninth",
}
HASHES = {"audio_mono-mic.zip": "275966d6610ac34999b58426beb119c3",
          "annotation.zip": "b39b78e63d3446f2e54ddb7a54df9b10"}


def replay(exe, role, data):
    with wave.open(io.BytesIO(data)) as wav, tempfile.TemporaryDirectory() as tmp:
        assert (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) == (1, 2, 44100)
        pcm = np.frombuffer(wav.readframes(wav.getnframes()), dtype="<i2")
        assert len(pcm) == wav.getnframes()
        path = Path(tmp) / "clip.f32"
        (pcm.astype("<f4") / 32768).tofile(path)
        return subprocess.check_output([str(exe), role, str(path), "44100"], text=True)


def validate_fft(exe):
    """Compare all returned bins against the independent NumPy real FFT."""
    errors = {}
    with tempfile.TemporaryDirectory() as tmp:
        for size in (2048, 4096, 8192):
            values = np.random.default_rng(size).standard_normal(size).astype("<f4")
            path = Path(tmp) / "test.f32"
            values.tofile(path)
            spectrum = subprocess.check_output([str(exe), "spectrum", str(path), "44100"], text=True)
            actual = np.fromstring(spectrum, sep=" ")
            expected = np.abs(np.fft.rfft(values * np.hanning(size)))[:-1]
            assert actual.shape == expected.shape
            errors[size] = float(np.max(np.abs(expected - actual)) / np.max(expected))
            assert errors[size] < 1e-5, errors
    return errors


def pitch_rows(annotations, rows, clip):
    notes = []
    contours = {}
    for ann in annotations:
        if ann["namespace"] not in ("pitch_contour", "note_midi"):
            continue
        string = int(ann["annotation_metadata"]["data_source"])
        if ann["namespace"] == "pitch_contour":
            contours[string] = ann["data"]
        else:
            notes.extend((note["time"], note["time"] + note["duration"], string, idx)
                         for idx, note in enumerate(ann["data"]))
    assert len(contours) == 6
    for row in rows:
        t = float(row["time"])
        left, right = t - 0.150, t + 0.025
        overlaps = [n for n in notes if n[0] < right and n[1] > left]
        if len(overlaps) != 1:
            continue
        start, end, string, idx = overlaps[0]
        if start > left or end < right:
            continue
        contour = contours[string]
        times = contour["time"]
        i = bisect_left(times, t)
        if not times:
            continue
        k = min((j for j in (i - 1, i) if 0 <= j < len(times)), key=lambda j: abs(times[j] - t))
        point = contour["value"][k]
        if abs(times[k] - t) > 0.006 or not point["voiced"] or point["frequency"] <= 0:
            continue
        fresh = bool(row["stable_hz"]) and row["held"] == "0"
        err = 1200 * math.log2(float(row["stable_hz"]) / point["frequency"]) if fresh else None
        yield (clip, 6 - string, idx, err, bool(int(row["held"])), float(row["rms"]) < float(row["gate"]))


def chord_rows(annotations, rows, clip):
    performed, = [a for a in annotations if a["namespace"] == "chord"
                  and a["annotation_metadata"]["data_source"]]
    notes = [(n["time"], n["time"] + n["duration"], round(n["value"]) % 12)
             for a in annotations if a["namespace"] == "note_midi" for n in a["data"]]
    for row in rows:
        t = float(row["time"])
        for idx, chord in enumerate(performed["data"]):
            if chord["time"] + 0.250 <= t < chord["time"] + chord["duration"] - 0.050:
                root, quality = chord["value"].split("/")[0].split(":")
                prediction = None
                if row["chord_root"] != "":
                    prediction = (ROOTS[int(row["chord_root"])], row["chord_quality"])
                # Independently of detector output, is the reference triad ringing
                # at the centre of the full 8,192-sample trailing Hann window?
                mid = t - 4095.5 / 44100
                active = {(pc - ROOTS.index(root)) % 12 for a, b, pc in notes if a <= mid < b}
                complete = ((quality == "maj" and active == {0, 4, 7}) or
                            (quality == "min" and active == {0, 3, 7}))
                yield (clip, idx, (root, QUALITIES.get(quality)), prediction, row["chord_evidence"], complete)
                break


def pitch_stats(rows):
    errors = [abs(r[3]) for r in rows if r[3] is not None]
    events = defaultdict(list)
    for row in rows:
        events[row[:3]].append(row[3])
    return {"frames": len(rows), "notes": len(events),
            "notes_with_hit50": sum(any(e is not None and abs(e) <= 50 for e in values) for values in events.values()),
            "fresh": len(errors), "held": sum(r[4] for r in rows),
            "below_gate_not_fresh": sum(r[3] is None and r[5] for r in rows),
            "median_abs": statistics.median(errors) if errors else None,
            "p90_abs": float(np.percentile(errors, 90)) if errors else None,
            "octave_pm50": sum(abs(e-1200) <= 50 for e in errors),
            **{f"within_{n}": sum(e <= n for e in errors) for n in (5, 10, 25, 50)}}


def chord_stats(rows):
    return {"frames": len(rows), "segments": len({r[:2] for r in rows}),
            "reported": sum(r[3] is not None for r in rows),
            "evidence": dict(Counter(r[4] for r in rows)),
            "root": sum(r[3] is not None and r[2][0] == r[3][0] for r in rows),
            "exact": sum(r[2] == r[3] for r in rows),
            "probable_exact": sum(r[2] == r[3] and r[4] == "probable" for r in rows),
            "same_root_power_error": sum(r[2] != r[3] and r[3] == (r[2][0], "power") for r in rows)}


def score(cases):
    prows, crows, pframes, cframes = [], [], 0, 0
    track_counts = Counter()
    for clip, annotations, data in cases:
        rows = list(csv.DictReader(io.StringIO(data)))
        if clip.endswith("_solo"):
            pframes += len(rows)
            track_counts["solo"] += 1
            prows.extend(pitch_rows(annotations, rows, clip))
        else:
            cframes += len(rows)
            track_counts["comp"] += 1
            crows.extend(chord_rows(annotations, rows, clip))
    eligible = [r for r in crows if r[2][1] is not None]
    return {
        "tracks": dict(track_counts), "pitch_total_frames": pframes,
        "pitch": pitch_stats(prows),
        "pitch_by_string": {s: pitch_stats([r for r in prows if r[1] == s]) for s in range(6, 0, -1)},
        "chord_total_frames": cframes, "chord_all_interior_frames": len(crows),
        "chord_all_interior_segments": len({r[:2] for r in crows}),
        "chord": chord_stats(eligible),
        "chord_by_quality": {q: chord_stats([r for r in eligible if r[2][1] == q])
                             for q in sorted({r[2][1] for r in eligible})},
        "chord_complete_triads": chord_stats([r for r in eligible if r[5]]),
        "chord_triads": chord_stats([r for r in eligible if r[2][1] in ("major", "minor")]),
        "pitch_by_player": {p: pitch_stats([r for r in prows if r[0][:2] == p])
                            for p in sorted({r[0][:2] for r in prows})},
        "chord_by_player": {p: chord_stats([r for r in eligible if r[0][:2] == p])
                            for p in sorted({r[0][:2] for r in eligible})},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runner", type=Path)
    parser.add_argument("data", type=Path, help="folder containing both unmodified ZIPs")
    parser.add_argument("--jobs", default=4, type=int)
    args = parser.parse_args()
    exe = args.runner.resolve()
    for file, digest in HASHES.items():
        with (args.data / file).open("rb") as stream:
            if hashlib.file_digest(stream, "md5").hexdigest() != digest:
                raise SystemExit(f"Unexpected archive checksum: {file}")
    fft_errors = validate_fft(exe)
    with zipfile.ZipFile(args.data / "annotation.zip") as labels, \
            zipfile.ZipFile(args.data / "audio_mono-mic.zip") as audio:
        names = sorted(Path(name).stem for name in labels.namelist() if name.endswith(".jams"))
        assert len(names) == len(set(names)) == 360
        def one(clip):
            mode = "pitch" if clip.endswith("_solo") else "chord"
            data = replay(exe, mode, audio.read(clip + "_mic.wav"))
            return clip, json.loads(labels.read(clip + ".jams"))["annotations"], data
        with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
            stats = score(pool.map(one, [name for name in names if name not in EXCLUDE]))
    stats["fft_max_bin_difference_over_peak"] = fft_errors
    print(json.dumps(stats, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
