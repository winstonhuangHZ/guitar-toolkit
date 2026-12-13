"""Score external tuner recordings. See PUBLIC-DATASETS.md; run from the command line with --help."""
import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
import gzip
import hashlib
import io
import json
import math
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile
import wave
import xml.etree.ElementTree as ET
import zipfile

import numpy as np

STAGES = ("raw", "stable", "display", "gauge")
TAGS = ("v0.9.0", "255e1a2")


def cli():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", choices=("idmt", "mdb"))
    parser.add_argument("archive", type=Path)
    parser.add_argument("current", type=Path)
    parser.add_argument("september", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--jobs", default=4, type=int)
    parser.add_argument("--metadata", type=Path, help="MedleyDB Metadata directory (mdb only)")
    return parser.parse_args()


def pcm(data):
    with wave.open(io.BytesIO(data)) as f:
        assert (f.getnchannels(), f.getframerate(), f.getsampwidth()) == (1, 44100, 2)
        samples = np.frombuffer(f.readframes(f.getnframes()), dtype="<i2")
        assert len(samples) == f.getnframes()
        return samples.astype("<f4") / 32768


def replay(samples, mode, executables):
    results = {}
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "audio.f32"
        samples.tofile(path)
        for tag, exe in executables.items():
            out = subprocess.check_output([str(exe), str(path), "44100", mode], text=True)
            data = list(csv.DictReader(io.StringIO(out)))
            assert len(data) == len(samples) // 2205
            results[tag] = data
    return results


def percs(v, q=(50, 90)):
    return np.percentile(v, q).tolist() if v else None


def csv_out(output, name, rows):
    if name.endswith(".gz"):
        stream = io.TextIOWrapper(gzip.GzipFile(filename=output / name, mode="wb", mtime=0), newline="")
    else:
        stream = (output / name).open("w", newline="")
    with stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def observed(row):
    """Measured frequencies and equivalent gauge readings as fractional MIDI, not reference F0."""
    def midi(key):
        return 69 + 12 * math.log2(float(row[key]) / 440) if row[key] else None
    result = dict(raw=midi("raw_hz"), stable=midi("stable_hz"))
    for name, col in (("display", "cents"), ("gauge", "gauge_cents")):
        result[name] = (float(row["target_midi"]) + float(row[col]) / 100
                        if row["target_midi"] and row[col] else None)
    return result


def idmt_one(tag, clip, preset, rows, midi, start, end):
    # MIDI labels test coarse note identity, never sub-semitone error.
    records = []
    frames = []
    for row in rows:
        t = float(row["time"])
        if not start < t <= end:
            continue
        age = round(t - start, 6)
        phase = ("attack" if age <= 0.25 else "settling" if age < 0.45
                 else "steady" if age <= 1.05 else "decay")
        obs = observed(row)
        frames.append(dict(case=clip, release=tag, preset=preset, phase=phase, **row))
        records.append((age, phase, obs, row["held"] == "1", int(row["target_midi"] or -1)))
    stats = []
    for stage in STAGES:
        def fresh(r):
            return r[2][stage] is not None and (stage == "raw" or not r[3])
        def coarse(r):
            return r[4] if stage in ("display", "gauge") else math.floor(r[2][stage] + 0.5)
        def matches(r):
            return fresh(r) and coarse(r) == midi
        latency = next((round(b[0] * 1000, 3) for a, b in zip(records, records[1:])
                        if matches(a) and matches(b)), None)
        for phase in ("attack", "steady", "decay"):
            window = [r for r in records if r[1] == phase]
            fine = [r[2][stage] * 100 for r in window if matches(r)]
            stats.append(dict(case=clip, release=tag, preset=preset, stage=stage, phase=phase,
                              eligible=len(window), fresh=sum(fresh(r) for r in window),
                              held=sum(r[3] for r in window) if stage != "raw" else 0,
                              matched=len(fine),
                              octave=sum(fresh(r) and abs(coarse(r)-midi) == 12 for r in window),
                              acquisition_ms=latency,
                              jitter=float(np.std(fine, ddof=1)) if len(fine) >= 4 else None))
    return stats, frames


def idmt(archive, executables, out, jobs):
    def one(name):
        packet = z.read(name)
        xml = ET.fromstring(packet)
        evt, = xml.findall("transcription/event")
        midi, string, fret = [int(evt.findtext(k)) for k in ("pitch", "stringNumber", "fretNumber")]
        assert midi == (40, 45, 50, 55, 59, 64)[string-1] + fret
        assert 0 <= fret <= 12 and 1 <= string <= 6
        start, end = [float(evt.findtext(k)) for k in ("onsetSec", "offsetSec")]
        wavname = name.replace("/annotation/", "/audio/").replace(".xml", ".wav")
        assert Path(wavname).name == xml.findtext("globalParameter/audioFileName")
        data = z.read(wavname)
        samples = pcm(data)
        clip = name.split("/")[2] + "/" + Path(name).stem
        metadata = dict(case=clip, wav_sha256=hashlib.sha256(data).hexdigest(),
                        xml_sha256=hashlib.sha256(packet).hexdigest())
        stats, frames = [], []
        for preset in (["chromatic", "standard"] if fret == 0 else ["chromatic"]):
            for tag, rows in replay(samples, preset, executables).items():
                a, b = idmt_one(tag, clip, preset, rows, midi, start, end)
                stats.extend(a)
                frames.extend(b)
        return metadata, stats, frames

    groups = defaultdict(list)
    clips, detailed, raw = [], [], []
    with zipfile.ZipFile(archive) as z, ThreadPoolExecutor(jobs) as pool:
        names = sorted(n for n in z.namelist() if "/dataset1/" in n and
                       n.endswith(".xml") and "Chords" not in n)
        assert len(names) == 312
        for info, stats, frames in pool.map(one, names):
            clips.append(info)
            raw.extend(frames)
            for row in stats:
                key = "/".join(row[k] for k in ("release", "preset", "phase", "stage"))
                groups[key].append(row)
                if row["phase"] == "steady" and row["stage"] == "stable":
                    detailed.append(row)
    result = {}
    for key, rows in groups.items():
        desc = {k: sum(r[k] for r in rows) for k in ("eligible", "fresh", "held", "matched", "octave")}
        if rows[0]["phase"] == "steady":
            acq = [r["acquisition_ms"] for r in rows if r["acquisition_ms"] is not None]
            jitter = [r["jitter"] for r in rows if r["jitter"] is not None]
            desc.update(clips=len(rows), acquired=len(acq), acquisition_ms_p50_p90=percs(acq),
                        jitter_clips=len(jitter), jitter_cents_p50_p90=percs(jitter))
        result[key] = desc
    csv_out(out, "idmt-sources.csv", clips)
    csv_out(out, "idmt-stable.csv", detailed)
    csv_out(out, "idmt-frames.csv.gz", raw)
    return result


def prepare_mdb(archive, metadata, selected):
    if not metadata:
        raise ValueError("--metadata path/to/medleydb/data/Metadata is required for mdb")
    with archive.open("rb") as f:
        assert hashlib.file_digest(f, "md5").hexdigest() == "31c1f6b4888e5fd108af91c69789a809"
    pattern = r"    filename: (.*?_STEM_\d+\.wav)\n    instrument: (.*)"
    instruments = {name[:-4]: inst for path in metadata.glob("*.yaml")
                   for name, inst in re.findall(pattern, path.read_text())}
    inventory = {}
    with tarfile.open(archive, "r:gz") as tar:
        for member in tar:
            if not member.isfile() or "/._" in member.name or ".RESYN." not in member.name:
                continue
            base = Path(member.name).name
            key = base.split(".RESYN")[0]
            inventory[key] = instruments[key]
            if inventory[key] == "electric bass":
                (selected / base).write_bytes(tar.extractfile(member).read())
    assert len(inventory) == 230 and not any("guitar" in x.lower() for x in inventory.values())
    assert len(list(selected.glob("*.wav"))) == len(list(selected.glob("*.csv"))) == 58


def mdb(archive, executables, out, jobs, metadata):
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        prepare_mdb(archive, metadata, folder)

        def one(path):
            name = path.name.split(".RESYN")[0]
            for tag, data in replay(pcm(path.read_bytes()), "chromatic", executables).items():
                csv_out(folder, name + "-" + tag + ".csv", data)
        with ThreadPoolExecutor(jobs) as pool:
            list(pool.map(one, sorted(folder.glob("*.wav"))))
        return score_mdb(folder, folder, out)


def runs(mask):
    edges = np.diff(np.r_[False, mask, False].astype(int))
    return zip(np.flatnonzero(edges == 1), np.flatnonzero(edges == -1))


def summary(errors):
    magnitude = np.abs(errors)
    median, p90, p95, p99, maximum = np.percentile(magnitude, [50, 90, 95, 99, 100])
    return dict(bias=float(errors.mean()), mae=float(magnitude.mean()),
                median_signed=float(np.median(errors)), median_abs=median,
                rmse=float(np.sqrt(np.mean(errors**2))), p90=p90, p95=p95, p99=p99,
                maximum=maximum, octave=int((np.abs(magnitude - 1200) <= 50).sum()),
                octave_buckets={str(m): int((np.abs(magnitude - 1200*m) <= 50).sum())
                                for m in (1, 2, 3, 4)},
                within={str(x): int((magnitude <= x).sum()) for x in (0.5, 1, 2, 3, 5)})


def score_mdb(selected, replay_dir, out):
    # References are needed for scoring but not re-published. Shards store observed
    # frequencies, actual targets and the two cents readouts. "=" repeats the
    # corresponding v0.9.0 value; an empty field means no observation.
    fields = ["raw_hz", "stable_hz", "held", "target_midi", "target_hz", "cents", "gauge_cents"]
    shards = 0
    rows = []
    sources = []
    arrays = defaultdict(list)
    opportunities = []
    totals = Counter()
    hop = 128 / 44100
    for case, wav in enumerate(sorted(selected.glob("*.wav")), 1):
        name = wav.name.split(".RESYN")[0]
        refpath = wav.with_suffix(".csv")
        annotation = np.loadtxt(refpath, delimiter=",")
        assert np.max(np.abs(annotation[:, 0] - np.arange(len(annotation)) * hop)) < 2e-6
        f0 = annotation[:, 1]
        readings = {}
        for tag in TAGS:
            with (replay_dir / (name + "-" + tag + ".csv")).open() as fin:
                readings[tag] = list(csv.DictReader(fin))
        a, b = [readings[tag] for tag in TAGS]
        assert [r["time"] for r in a] == [r["time"] for r in b]
        times = np.array([float(r["time"]) for r in a])
        k = np.rint(times / hop).astype(int)
        in_file = k < len(f0)
        ref = np.where(in_file, f0[k.clip(max=len(f0)-1)], np.nan)
        eligible = (55 <= ref) & (ref <= 1400)
        totals.update(frames=len(a), unlabelled=int((~in_file).sum()), silent=int((ref == 0).sum()),
                      out_of_range=int(((ref > 0) & ~eligible).sum()), in_range=int(eligible.sum()))
        sources.append(dict(case=case, stem=name, eligible=int(eligible.sum()),
                            wav_sha256=hashlib.sha256(wav.read_bytes()).hexdigest(),
                            csv_sha256=hashlib.sha256(refpath.read_bytes()).hexdigest()))
        # Last 104 labels span 103 hops, about 299 ms, including the aligned label.
        history = np.lib.stride_tricks.sliding_window_view(f0, 104)[(k - 103).clip(0, len(f0)-104)]
        lo, hi = history.min(axis=1), history.max(axis=1)
        steady = eligible & (k >= 103) & (lo >= 55) & (hi <= 1400) & (hi <= lo * 2**(5/1200))
        for key, value in dict(case=np.full(len(a), case), time=times, ref=ref,
                               eligible=eligible, steady=steady).items():
            arrays[key].append(value)
        # No note events are supplied. Use only isolated voiced entries following
        # 100 ms of unvoiced labels, with a full 300 ms of in-range F0 to lock on.
        off = totals["frames"] - len(a)
        for start, end in runs(f0 > 0):
            if start < 35 or np.any(f0[start-35:start] > 0) or end - start < 105:
                continue
            if np.any((f0[start:start+105] < 55) | (f0[start:start+105] > 1400)):
                continue
            t = start * hop
            i, j = np.searchsorted(times, [t, t + 0.300])
            if j-i >= 2 and eligible[i:j].all():
                opportunities.append((off+i, off+j, t))
        for tag, data in readings.items():
            for field in fields:
                arrays[tag, field].append(np.array([float(r[field] or "nan") for r in data]))
        for i in np.flatnonzero(eligible):
            r = dict(case=case, time=a[i]["time"], steady=int(steady[i]))
            r.update({key: a[i][key] for key in fields})
            r.update({"old_" + key: ("=" if a[i][key] == b[i][key] else b[i][key]) for key in fields})
            rows.append(r)
            if len(rows) == 18000:
                shards += 1
                csv_out(out, f"mdb-frames-{shards:02d}.csv.gz", rows)
                rows.clear()
    if rows:
        csv_out(out, f"mdb-frames-{shards+1:02d}.csv.gz", rows)
    assert len(sources) == 58
    csv_out(out, "mdb-sources.csv", sources)
    x = {k: np.concatenate(v) for k, v in arrays.items()}
    ref = np.where(x["eligible"], x["ref"], np.nan)
    truth = np.floor(69.5 + 12 * np.log2(ref/440))
    masks = {"all": x["eligible"], "steady": x["steady"],
             "steady_E2_E6": x["steady"] & (ref >= 440 * 2**(-29/12)) & (ref <= 440 * 2**(19/12))}
    results = dict(totals=dict(totals))
    for tag in TAGS:
        for stage, field in zip(STAGES, ("raw_hz", "stable_hz", "cents", "gauge_cents")):
            values = x[tag, field]
            held = (x[tag, "held"] == 1) & (stage != "raw")
            if stage in ("display", "gauge"):
                target = x[tag, "target_midi"]
                errors = values - 1200 * np.log2(ref / x[tag, "target_hz"])
            else:
                target = np.floor(69.5 + 12 * np.log2(values / 440))
                errors = 1200 * np.log2(values / ref)
            valid = np.isfinite(errors) & ~held
            identity = target == truth
            hits = valid & (np.abs(errors) <= 5)
            if stage in ("display", "gauge"):
                hits &= identity
            for cohort, mask in masks.items():
                fresh = mask & valid
                close = fresh & (np.abs(errors) <= 50)
                idx = np.flatnonzero(fresh)[np.argmax(np.abs(errors[fresh]))]
                outlier = dict(case=int(x["case"][idx]), time=x["time"][idx], error=errors[idx])
                metrics = summary(errors[fresh])
                metrics.update(eligible=int(mask.sum()), fresh=int(fresh.sum()),
                               held=int((mask & held & np.isfinite(errors)).sum()),
                               same_note=int((fresh & identity).sum()), worst=outlier,
                               close=int(close.sum()), close_stats=summary(errors[close]),
                               correct_target_within={str(c): int((fresh & identity & (np.abs(errors) <= c)).sum())
                                                      for c in (0.5, 1, 2, 3, 5)})
                if cohort == "all":
                    latencies = []
                    for i, j, t in opportunities:
                        found = np.flatnonzero(hits[i:j-1] & hits[i+1:j])
                        if len(found):
                            latencies.append((x["time"][i+found[0]+1] - t) * 1000)
                    metrics.update(opportunities=len(opportunities), acquired=len(latencies),
                                   acquisition_ms_p50_p90=percs(latencies))
                else:
                    jitter_ok = close & identity if stage in ("display", "gauge") else close
                    jitter = [np.std(errors[i:j], ddof=1) for i, j in runs(jitter_ok)
                              if j-i >= 4 and x["case"][i] == x["case"][j-1]]
                    metrics.update(jitter_runs=len(jitter), jitter_cents_p50_p90=percs(jitter))
                results["/".join((tag, cohort, stage))] = metrics
    return results


def main():
    opt = cli()
    opt.output.mkdir(parents=True, exist_ok=True)
    executables = dict(zip(TAGS, (opt.current.resolve(), opt.september.resolve())))
    args = (opt.archive, executables, opt.output, opt.jobs)
    result = idmt(*args) if opt.corpus == "idmt" else mdb(*args, opt.metadata)
    (opt.output / (opt.corpus + ".json")).write_text(json.dumps(result, indent=2, sort_keys=True, allow_nan=False) + "\n")


if __name__ == "__main__":
    main()
