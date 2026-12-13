"""Run the original GuitarSet scorer plus prespecified external and temporal guards.

Dependencies: acoustic.py at a5194f4 (point PYTHONPATH at Scripts/benchmarks/acoustic).
--dev excludes GuitarSet 04/05 and IDMT. No building or modification of app sources.
"""
import argparse
import csv
import gzip
import hashlib
import io
import json
import sys
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import zipfile
from xml.etree import ElementTree as ET

import numpy as np
import acoustic as ac


def label(chord):
    root, qual = chord["value"].split("/")[0].split(":")
    return (root, ac.QUALITIES[qual]) if qual in ac.QUALITIES else None


def read_name(row):
    if not row["chord_root"]:
        return None
    return ac.ROOTS[int(row["chord_root"])], row["chord_quality"]


def chord_guards(clip, annotations, frames):
    mapped = [r for r in ac.chord_rows(annotations, frames, clip) if r[2][1] is not None]
    data = Counter()
    groups = defaultdict(list)
    expected = {}
    delays = []
    for r in mapped:
        groups[r[1]].append(r[3])
        expected[r[1]] = r[2]
        if r[2][1] != "power":
            data["non_power"] += 1
            data["wrong_power_any_root"] += int(bool(r[3]) and r[3][1] == "power")
        if r[3] and r[3][1] == "power":
            data["predicted_power"] += 1
        if r[3] != r[2] and r[4] == "probable":
            data["wrong_probable"] += 1
    for idx, predictions in groups.items():
        for left, mid, right in zip(predictions, predictions[1:], predictions[2:]):
            if left and mid and right:
                data["adjacent_named_triples"] += 1
                data["isolated_wrong_name"] += int(mid not in (left, right, expected[idx]))
        for a, b in zip(predictions, predictions[1:]):
            data["adjacent"] += 1
            data["blank_switch"] += int((a is None) != (b is None))
            if a and b:
                data["adjacent_named"] += 1
                data["label_switch"] += int(a != b)
    performed, = [a for a in annotations if a["namespace"] == "chord"
                  and a["annotation_metadata"]["data_source"]]
    samples = [(float(row["time"]), read_name(row)) for row in frames]
    for old, new in zip(performed["data"], performed["data"][1:]):
        before, after = label(old), label(new)
        t = new["time"]
        if (not before or not after or before == after or new["duration"] < 0.75 or
                abs(old["time"] + old["duration"] - t) > 0.01):
            continue
        window = [(end-t, pred) for end, pred in samples if t <= end < t+0.70]
        if len(window) < 6:
            continue
        data["transitions"] += 1
        data["first_hit_by_200ms"] += int(any(p == after and age <= 0.2000001 for age,p in window))
        data["old_label_after_250ms"] += int(any(p == before and age >= 0.25 for age,p in window))
        first = next((dt for (_, a), (dt, b) in zip(window, window[1:]) if a == b == after), None)
        if first is not None:
            data["locked_by_700ms"] += 1
            data["locked_by_350ms"] += int(first <= 0.35)
            delays.append(first * 1000)
    return mapped, data, delays


def evaluate(args):
    for file, expected in ac.HASHES.items():
        with (args.data / file).open("rb") as f:
            assert hashlib.file_digest(f, "md5").hexdigest() == expected
    fft = ac.validate_fft(args.exe)
    lanes = defaultdict(list)
    tracks = {}
    extra = defaultdict(Counter)
    times = defaultdict(list)
    cache = args.out / "frames"
    cache.mkdir(exist_ok=True)
    with zipfile.ZipFile(args.data / "annotation.zip") as labs, zipfile.ZipFile(args.data / "audio_mono-mic.zip") as wav:
        names = sorted(Path(item).stem for item in labs.namelist() if item.endswith(".jams"))
        assert len(set(names)) == len(names) == 360
        names = [n for n in names if n not in ac.EXCLUDE and (not args.dev or n[:2] < "04")
                 and (not args.chords_only or n.endswith("_comp"))]
        if not args.dev and not args.rescore:
            # Stream reserved performances before the development set.
            names.sort(key=lambda s: (not s.endswith("_comp"), s[:2] < "04", s))
        val_names = [s for s in names if s.endswith("_comp") and s[:2] >= "04"]
        def one(clip):
            mode = "chord" if clip.endswith("_comp") else "pitch"
            if args.rescore:
                return clip, gzip.decompress((cache / (clip + ".csv.gz")).read_bytes()).decode()
            output = ac.replay(args.exe, mode, wav.read(clip + "_mic.wav"))
            (cache / (clip + ".csv.gz")).write_bytes(gzip.compress(output.encode(), mtime=0))
            return clip, output
        def cases(pool):
            for clip, output in pool.map(one, names):
                annotations = json.loads(labs.read(clip + ".jams"))["annotations"]
                if clip.endswith("_comp"):
                    rows, checks, delays = chord_guards(clip, annotations, list(csv.DictReader(io.StringIO(output))))
                    tracks[clip] = dict(all=ac.chord_stats(rows),
                                        complete=ac.chord_stats([r for r in rows if r[5]]),
                                        power=ac.chord_stats([r for r in rows if r[2][1] == "power"]),
                                        transitions=dict(checks))
                    for key in ("pooled", "validation_04_05" if clip[:2] in ("04","05") else "dev_00_03"):
                        lanes[key].extend(rows)
                        extra[key].update(checks)
                        times[key].extend(delays)
                    if val_names and clip == val_names[-1]:
                        key = "validation_04_05"
                        group = lanes[key]
                        val = dict(all=ac.chord_stats(group),
                                   complete=ac.chord_stats([r for r in group if r[5]]),
                                   power=ac.chord_stats([r for r in group if r[2][1] == "power"]),
                                   **dict(extra[key]))
                        save(args.out / "validation.json", val)
                yield clip, annotations, output
        with ThreadPoolExecutor(args.jobs) as pool:
            stats = ac.score(cases(pool))
    stats["fft_max_bin_difference_over_peak"] = fft
    save(args.out / "guitarset.json", stats)
    guards = {}
    for key, rows in lanes.items():
        guards[key] = dict(all=ac.chord_stats(rows), complete=ac.chord_stats([r for r in rows if r[5]]),
                           power=ac.chord_stats([r for r in rows if r[2][1]=="power"]), **dict(extra[key]),
                           lock_ms_p50_p90=np.percentile(times[key], [50,90]).tolist() if times[key] else None)
    save(args.out / "guards.json", guards)
    save(args.out / "tracks.json", tracks)
    print(json.dumps(guards, indent=2), flush=True)


def external(args):
    with zipfile.ZipFile(args.idmt) as z:
        names = sorted(n for n in z.namelist() if "/dataset1/" in n and n.endswith(".xml"))
        assert len(names) == 400
        def one(name):
            xml = ET.fromstring(z.read(name))
            notes = xml.findall("transcription/event")
            pitches = [int(n.findtext("pitch")) for n in notes]
            onset = min(float(n.findtext("onsetSec")) for n in notes)
            offset = min(float(n.findtext("offsetSec")) for n in notes)
            bass = min(pitches)
            if len(notes) == 1:
                expected = None
            else:
                norm = {(p-bass)%12 for p in pitches}
                assert norm in ({0,3,7}, {0,4,7})
                expected = (ac.ROOTS[bass%12], "major" if 4 in norm else "minor")
            wav_name = name.replace("/annotation/", "/audio/").replace(".xml", ".wav")
            audio = z.read(wav_name)
            output = ac.replay(args.exe, "chord", audio)
            frames = [r for r in csv.DictReader(io.StringIO(output))
                      if 0.25 <= round(float(r["time"])-onset, 6) < 1.25 and float(r["time"]) <= offset]
            names2 = [read_name(r) for r in frames]
            n = sum(bool(v) for v in names2)
            assert frames
            stats = dict(clips=1, frames=len(frames), reported=n, named_majority=int(n*2>len(frames)),
                         probable=sum(r["chord_evidence"] == "probable" for r in frames),
                         power=sum(p is not None and p[1] == "power" for p in names2))
            if expected:
                exact = names2.count(expected)
                stats.update(exact=exact, correct_majority=int(exact*2>len(frames)),
                             root=sum(p is not None and p[0] == expected[0] for p in names2))
            return {"clip":name.split("/")[2] + "/" + Path(name).stem,
                    "sha256":hashlib.sha256(audio).hexdigest(), "type":expected[1] if expected else "single",
                    "stats":stats}
        with ThreadPoolExecutor(args.jobs) as pool:
            detail = list(pool.map(one, names))
    summary = defaultdict(Counter)
    for entry in detail:
        summary[entry["type"]].update(entry["stats"])
        if entry["type"] != "single":
            summary["triads"].update(entry["stats"])
    assert summary["triads"]["clips"] == 88 and summary["single"]["clips"] == 312
    save(args.out / "idmt-chords.json", summary)
    save(args.out / "idmt-clip-detail.json", detail)
    print(json.dumps(summary, indent=2), flush=True)


def save(path, stats):
    path.write_text(json.dumps(stats, indent=2, sort_keys=True, allow_nan=False)+"\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=lambda s: Path(s).resolve())
    parser.add_argument("data", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--idmt", type=Path)
    parser.add_argument("--rescore", action="store_true", help="Reuse this run's saved GuitarSet frames only")
    parser.add_argument("--dev", action="store_true")
    parser.add_argument("--chords-only", action="store_true")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    if args.idmt and not args.dev and not args.rescore:
        external(args)
    evaluate(args)
