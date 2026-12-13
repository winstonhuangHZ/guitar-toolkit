#!/usr/bin/env python3
"""Generate deterministic guitar-like signals and score the unchanged toolkit DSP."""
import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
import gzip
import io
import json
import math
from pathlib import Path
import subprocess
import tempfile

import numpy as np

ON, OFF, DURATION = 0.50, 2.50, 3.00
TONES = [
    ("standard", 40), ("standard", 45), ("standard", 50), ("standard", 55),
    ("standard", 59), ("standard", 64), ("dadgad", 38), ("dadgad", 57),
    ("dadgad", 62), ("dropC", 36), ("eight", 30), ("eight", 35),
]
OFFSETS = [-17.3, -4.4, -0.35, 0, 0.35, 1.7, 13.25]
SCENARIOS = {
    # sine, first-partial gain, inharmonicity B, dBFS peak scale, SNR, pluck/noise transient
    "sine":       (True,  1.00, 0,      -15, None, False),
    "pluck":      (False, 1.00, 0,      -15, None, True),
    "weak_f0":    (False, 0.04, 0,      -15, None, True),
    "stretched":  (False, 0.22, 0.0007, -15, None, True),
    "quiet":      (False, 1.00, 0,      -45, None, True),
    "room_15db":  (False, 1.00, 0,      -22, 15,   True),
    "stress_5db": (False, 0.10, 0.0007, -30, 5,    True),
}


def generate(sr, midi, detune, scenario, seed):
    sine, fundamental, stiff, level, snr, transient = SCENARIOS[scenario]
    target_hz = 440 * 2 ** ((midi - 69) / 12)
    reference_hz = target_hz * 2 ** (detune / 1200)
    t = np.arange(round(sr * DURATION)) / sr
    u = t[(t >= ON) & (t < OFF)] - ON
    rng = np.random.default_rng(seed)
    y = np.zeros_like(t)
    x = np.zeros_like(u)
    for k in range(1, 2 if sine else 13):
        # Stiff-string law normalised to preserve the exact first partial.
        f = reference_hz * k * math.sqrt((1 + stiff * k*k) / (1 + stiff))
        a = 1.0 if sine else (fundamental if k == 1 else 1.3/k**0.84)
        env = 1 if sine else np.exp(-u / (1.65 / k**0.4))
        x += a * env * np.sin(2*np.pi*f*u + rng.uniform(0, 2*np.pi))
    x *= np.minimum(u / 0.006, 1)
    if transient:
        n = rng.normal(size=len(u))
        x += 0.38 * np.exp(-u/0.009) * (n - np.r_[0, n[:-1]])
    x *= (10**(level/20)) / np.max(np.abs(x))
    y[(t >= ON) & (t < OFF)] = x
    if snr is not None:
        steady_rms = np.sqrt(np.mean(x[(u >= 0.35) & (u < 0.75)]**2))
        white = rng.normal(size=len(y))
        room = (white + 0.45*np.r_[0, white[:-1]]
                + 0.38*np.sin(2*np.pi*50*t) + 0.19*np.sin(2*np.pi*100*t))
        y += room/np.sqrt(np.mean(room**2))*steady_rms*10**(-snr/20)
    assert np.max(np.abs(y)) < 1
    return y.astype("<f4"), target_hz, reference_hz


def phase(t):
    if t <= ON: return "pre"
    if t <= ON+0.25: return "attack"
    if t < ON+0.45: return "settling"
    if t <= ON+1.05: return "steady"
    if t <= OFF: return "decay"  # late window; sine does not itself decay
    return "tail"


def val(v):
    return float(v) if v else None


def cents(f, r):
    return 1200 * math.log2(f/r) if f and r else None


def one(i, case, replay):
    sr, preset, midi, detune, scenario = case
    seed = 741091 + i
    samples, target, ref = generate(sr, midi, detune, scenario, seed)
    manifest = dict(case=i,sample_rate=sr,preset=preset,midi=midi,detune_cents=detune,
                    scenario=scenario,seed=seed,target_hz=target,reference_f0_hz=ref)
    rows = []
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp)/"audio.f32"
        samples.tofile(path)
        for label, exe in replay.items():
            output = subprocess.run([str(exe), str(path), str(sr), preset],
                                    check=True, capture_output=True, text=True).stdout
            for row in csv.DictReader(io.StringIO(output)):
                t = float(row["time"])
                ph = phase(t)
                a, b = val(row["raw_hz"]), val(row["stable_hz"])
                d, h = val(row["cents"]), val(row["target_hz"])
                dg = val(row["gauge_cents"])
                match = (int(row["target_midi"]) == midi) if row["target_midi"] else False
                voiced = ph not in ("pre","tail")
                d_error = d - cents(ref, h) if d is not None and h and voiced else None
                rows.append(dict(case=i,release=label,phase=ph,**row,
                                 target_correct=int(match),raw_error=cents(a,ref) if voiced else None,
                                 stable_error=cents(b,ref) if voiced else None,
                                 display_error=d_error,
                                 gauge_error=dg-cents(ref,h) if dg is not None and h and voiced else None))
    return manifest, rows


def summarize(rows, stage):
    # Error distribution conditions on fresh readings; threshold accuracy also
    # reports the full opportunity denominator. A wrong target never passes the
    # displayed accuracy numerator, even if the numerical error is small.
    fresh = [r for r in rows if r[stage+"_error"] is not None and
             (stage == "raw" or r["held"] == "0")]
    errors = np.array([r[stage+"_error"] for r in fresh])
    ae = np.abs(errors)
    good = np.array([stage not in ("display","gauge") or bool(r["target_correct"]) for r in fresh], dtype=bool)
    return dict(eligible=len(rows),fresh=len(fresh),
                wrong_target=sum(not r["target_correct"] for r in fresh) if stage in ("display","gauge") else None,
                bias=float(np.mean(errors)) if len(ae) else None,
                mae=float(np.mean(ae)) if len(ae) else None,
                signed_median=float(np.median(errors)) if len(ae) else None,
                median_abs=float(np.median(ae)) if len(ae) else None,
                rmse=float(np.sqrt(np.mean(errors**2))) if len(ae) else None,
                p90_p95_p99_abs=np.percentile(ae,[90,95,99]).tolist() if len(ae) else None,
                max_abs=float(np.max(ae)) if len(ae) else None,
                within={str(n):int(np.sum((ae <= n)&good)) for n in (0.5,1,2,3,5)},
                octave_near_pm50={str(k):int(np.sum(np.abs(ae-1200*k) <= 50)) for k in range(1,5)})


def tracking(clips, stage):
    latencies, jitter = [], []
    for rows in clips.values():
        good = 0
        for r in rows:
            e = r[stage+"_error"]
            ok = (e is not None and abs(e) <= 5 and
                  (stage == "raw" or r["held"] == "0") and
                  (stage not in ("display","gauge") or r["target_correct"]))
            good = good + 1 if ok else 0
            if good == 2:
                latencies.append((float(r["time"])-ON)*1000)
                break
        x = [r[stage+"_error"] for r in rows if r["phase"]=="steady" and
             r[stage+"_error"] is not None and abs(r[stage+"_error"])<=50 and
             (stage=="raw" or r["held"]=="0") and (stage not in ("display","gauge") or r["target_correct"])]
        if len(x) >= 4:
            jitter.append(float(np.std(x,ddof=1)))
    return dict(clips=len(clips),acquired=len(latencies),jitter_clips=len(jitter),
                acquisition_ms_p50_p90=np.percentile(latencies,[50,90]).tolist() if latencies else None,
                jitter_cents_p50_p90=np.percentile(jitter,[50,90]).tolist() if jitter else None)


def open_csv(path):
    if path.suffix == ".gz":
        return io.TextIOWrapper(gzip.GzipFile(filename=path, mode="wb", mtime=0), newline="")
    return path.open("w",newline="")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("current",type=Path)
    p.add_argument("september",type=Path)
    p.add_argument("output",type=Path)
    p.add_argument("--jobs",type=int,default=8)
    p.add_argument("--emit-pcm",type=Path,help="Optional dump of generated Float32 WAV payloads as .f32")
    a = p.parse_args()
    a.output.mkdir(parents=True,exist_ok=True)
    replay = {"v0.9.0":a.current.resolve(),"255e1a2":a.september.resolve()}
    run(a, replay, full_cases())


def full_cases():
    # Full tuning × fractional cents grid at both rates for clean/decayed cases;
    # stress conditions use one of two rates per offset, balanced deterministically.
    return [(sr,preset,midi,offset,condition) for j,(preset,midi) in enumerate(TONES)
             for k,offset in enumerate(OFFSETS) for l,condition in enumerate(SCENARIOS)
             for sr in ((44100,48000) if l<2 else ((44100,48000)[(j+k+l)%2],))]


def run(a, replay, cases):
    buckets, clips, quiet = defaultdict(list),defaultdict(lambda:defaultdict(list)),defaultdict(lambda:[0,0,0])
    with open_csv(a.output/"calibration-manifest.csv") as manifest, open_csv(a.output/"calibration-frames.csv.gz") as raw,          ThreadPoolExecutor(max_workers=a.jobs) as pool:
        ma, fr = None,None
        results = pool.map(lambda v: one(*v,replay),enumerate(cases))
        for m, rows in results:
            for label in replay:
                times = [float(r["time"]) for r in rows if r["release"] == label]
                if len(times) != 60 or not np.allclose(times, np.arange(1, 61) / 20):
                    raise ValueError(f"Unexpected timing in {label} case {m['case']}")
            if ma is None:
                ma=csv.DictWriter(manifest,m.keys()); ma.writeheader()
                fr=csv.DictWriter(raw,rows[0].keys()); fr.writeheader()
            ma.writerow(m)
            if a.emit_pcm:
                a.emit_pcm.mkdir(parents=True,exist_ok=True)
                case=cases[m["case"]]
                generate(case[0],case[2],case[3],case[4],m["seed"])[0].tofile(a.emit_pcm/f'{m["case"]:04d}.f32')
            for r in rows:
                fr.writerow({k:format(v,".9g") if isinstance(v,float) else v for k,v in r.items()})
                ph=r["phase"]
                key=(r["release"],m["scenario"])
                if ph in ("pre","tail"):
                    z=quiet[key+(ph,)]
                    z[0]+=1; z[1]+=bool(r["raw_hz"]); z[2]+=bool(r["stable_hz"])
                else:
                    buckets[key+(ph,)].append(r)
                    clips[key][m["case"]].append(r)
    stages=("raw","stable","display","gauge")
    summary={release:{scenario:{
        "conditions":{ph:{stage:summarize(buckets[(release,scenario,ph)],stage) for stage in stages}
                      for ph in ("attack","settling","steady","decay")},
        "tracking":{stage:tracking(clips[(release,scenario)],stage) for stage in stages},
        "silent_windows":{ph:dict(zip(("frames","raw_voiced","stable_voiced"),quiet[(release,scenario,ph)]))
                          for ph in ("pre","tail")}
    } for scenario in SCENARIOS} for release in replay}
    (a.output/"calibration-summary.json").write_text(json.dumps(summary,indent=2,allow_nan=False)+"\n")


    return summary


if __name__=="__main__":
    main()
