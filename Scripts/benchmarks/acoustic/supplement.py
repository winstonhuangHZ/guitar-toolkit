#!/usr/bin/env python3
"""Score isolated acoustic material using the shared portable replay executable."""
import argparse
import csv
import io
import json
import math
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import statistics as st
import subprocess
import tempfile

import numpy as np


def command(*args, **kw):
    return subprocess.run(args, check=True, stdout=subprocess.PIPE, **kw).stdout


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def read_rows(replay, audio, sr, mode, onset_fraction):
    with tempfile.TemporaryDirectory() as folder:
        raw = Path(folder) / "clip.f32"
        pcm = command("ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", "1",
                      "-f", "f32le", "pipe:1", input=audio)
        raw.write_bytes(pcm)
        # First 10 ms block at or above the chosen fraction of peak 10 ms RMS. This estimates
        # attack for alignment only; it does not modify the replayed waveform.
        x = np.frombuffer(pcm, dtype="<f4")
        block = sr // 100
        energy = (x[:len(x)//block*block].reshape(-1, block)**2).mean(axis=1)
        if not len(energy) or not max(energy) > 0:
            raise ValueError("Silent or empty recording")
        onset = int(np.flatnonzero(energy >= max(energy)*onset_fraction**2)[0]) * block / sr
        rows = list(csv.DictReader(io.StringIO(command(str(replay), mode, str(raw), str(sr)).decode())))
        return onset, rows


def pitch(replay, job, onset_fraction):
    meta, audio, mode = job
    onset, rows = read_rows(replay, audio, 44100, mode, onset_fraction)
    stats = dict(name=meta["name"], source=meta["source"], string=meta["string_number"],
                 fret=meta["fret"], note=meta["note_name"], mode=mode, onset=onset)
    nominal = hz(meta["midi_number"])
    for lo, hi, win in [(0.15, 0.75, "early"), (0.75, 1.5, "late")]:
        frames = [r for r in rows if lo <= float(r["time"])-onset < hi]
        stats[win] = len(frames)
        for col in ["raw_hz", "stable_hz"]:
            errors = [1200*math.log2(float(r[col])/nominal) for r in frames if r[col] and float(r[col]) > 0]
            stats[f"{win}_{col}_voiced"] = len(errors)
            stats[f"{win}_{col}_correct"] = sum(-50 <= e < 50 for e in errors)
            stats[f"{win}_{col}_octave"] = sum(1150 <= abs(e) < 1250 for e in errors)
            stats[f"{win}_{col}_median_nominal_cents"] = round(st.median(errors), 3) if errors else None
        if mode == "standard":
            matched = [r for r in frames if r["target_midi"] == str(meta["midi_number"])]
            stats[win+"_target_correct"] = len(matched)
            stats[win+"_target_within_50c"] = sum(
                bool(r["target_cents"]) and -50 <= float(r["target_cents"]) < 50 for r in matched
            )
        stats[win+"_held"] = sum(r["held"] == "1" for r in frames)
    return stats


def chord(replay, wav, onset_fraction):
    true_name = wav.name.split("_")[1]
    expected = {"Am": ("9", "minor"), "C": ("0", "major"),
                "F": ("5", "major"), "Dm": ("2", "minor")}[true_name]
    onset, rows = read_rows(replay, wav.read_bytes(), 48000, "chord", onset_fraction)
    frames = [r for r in rows if 0.25 <= float(r["time"])-onset < 1.25]
    predictions = [(r["chord_root"], r["chord_quality"]) for r in frames]
    return dict(name=wav.name, model=wav.name.split("_")[0], expected=true_name, onset=onset,
                frames=len(frames), voiced=sum(bool(a) for a,b in predictions),
                exact=predictions.count(expected), majority=bool(frames) and predictions.count(expected)*2 > len(frames),
                predictions={":".join(k) if k[0] else "none":v for k,v in Counter(predictions).most_common()},
                evidence=dict(Counter(r["chord_evidence"] for r in frames)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("replay", type=lambda p: Path(p).resolve())
    parser.add_argument("output", type=Path)
    parser.add_argument("--fretboard", nargs="*", type=Path, default=[])
    parser.add_argument("--gada", type=Path)
    parser.add_argument("--onset-fraction", type=float, default=0.10)
    args = parser.parse_args()
    if not 0 < args.onset_fraction <= 1:
        parser.error("--onset-fraction must be > 0 and <= 1")
    out = {}
    with ThreadPoolExecutor(max_workers=4) as workers:
        if args.fretboard:
            import pyarrow.parquet as parquet
            rows = []
            for source in args.fretboard:
                rows += [r for r in parquet.read_table(source).to_pylist() if r["guitar_type"] == "acoustic"]
            jobs = []
            for row in rows:
                audio = row.pop("audio")
                meta = dict(row, name=audio["path"])
                jobs.append((meta, audio["bytes"], "pitch"))
                if row["fret"] == 0:
                    jobs.append((meta, audio["bytes"], "standard"))
            assert len({(r[0]["source"],r[0]["string_number"],r[0]["fret"],r[2]) for r in jobs}) == len(jobs)
            out["pitch"] = list(workers.map(lambda j: pitch(args.replay, j, args.onset_fraction), jobs))
        if args.gada:
            clips = sorted(w for w in args.gada.glob("*.wav") if w.name.startswith(("TBJ0BS_", "VintageV300VSB_")))
            assert len(clips) == 8
            out["chord"] = list(workers.map(lambda w: chord(args.replay, w, args.onset_fraction), clips))
    args.output.write_text(json.dumps(out, indent=2) + "\n")
