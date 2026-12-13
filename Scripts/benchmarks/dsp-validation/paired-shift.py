#!/usr/bin/env python3
"""Paired fractional-cent shift test on real IDMT plucks. Requires NumPy, SciPy, and precision replay."""
import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
import io
import json
from fractions import Fraction
import math
from pathlib import Path
import subprocess
import tempfile
import wave
import xml.etree.ElementTree as ET
import zipfile
import numpy as np
from scipy.signal import firwin, resample_poly

SR=44100
DEFAULT_CENTS=(0.1,0.5,1,2,5,7,10,25)

def resampling_ratio(shift):
    for limit in (8192,32768,65536,131072):
        f=Fraction(2**(-shift/1200)).limit_denominator(limit)
        if abs(-1200*math.log2(float(f))-shift)<0.00005:
            return f
    raise ValueError(f"Cannot represent shift {shift} with enough precision")

def read(exe,samples):
    with tempfile.TemporaryDirectory() as d:
        path=Path(d)/"audio.f32"
        np.asarray(samples,dtype="<f4").tofile(path)
        p=subprocess.run([str(exe),str(path),str(SR),"chromatic"],check=True,capture_output=True,text=True)
        return list(csv.DictReader(io.StringIO(p.stdout)))

def med(rows,field):
    x=[float(row[field]) for row in rows if row[field] and (field=="raw_hz" or row["held"]=="0")]
    return float(np.median(x)) if len(x)>=4 else None

def one(z,name,executables,shifts):
    a=ET.fromstring(z.read(name)); event,=a.findall("transcription/event")
    midi=int(event.findtext("pitch"))
    start,end=(float(event.findtext(k)) for k in ("onsetSec","offsetSec"))
    wav=name.replace("/annotation/","/audio/").replace(".xml",".wav")
    with wave.open(io.BytesIO(z.read(wav))) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth()) == (SR,1,2)
        src=np.frombuffer(w.readframes(w.getnframes()),dtype="<i2").astype(np.float32)/32768
    sig={0:src}
    for c,(r,window) in shifts.items():
        sig[c]=resample_poly(src,r.numerator,r.denominator,window=window)
    rows=[]
    for version,binary in executables.items():
        base={}
        for shift,data in sig.items():
            ratio=float(shifts[shift][0]) if shift else 1
            frames=[r for r in read(binary,data) if (start+0.45)*ratio<=float(r["time"])<=min(end,start+1.05)*ratio]
            selected={f:med(frames,f) for f in ("raw_hz","stable_hz")}
            gauge=med(frames,"gauge_cents")
            targets={r["target_midi"] for r in frames if r["held"]=="0" and r["gauge_cents"]}
            selected["gauge_cents"]=gauge if targets=={str(midi)} else None
            if not shift:
                base=selected
            else:
                realshift=-1200*math.log2(ratio)
                for field in selected:
                    x,y=base[field],selected[field]
                    delta=None if x is None or y is None else (y-x if field=="gauge_cents" else 1200*math.log2(y/x))
                    offnote=(None if field=="gauge_cents" or delta is None else
                        any(math.floor(69.5+12*math.log2(f/440)) != midi for f in (x,y)))
                    rows.append(dict(clip=name,version=version,nominal_midi=midi,shift=shift,
                                     exact_shift=realshift,stage=field,baseline_value=x,shifted_value=y,
                                     measured_shift=delta,error=None if delta is None else delta-realshift,
                                     off_nominal_note=offnote))
    return rows

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("idmt_zip",type=Path);p.add_argument("baseline",type=Path)
    p.add_argument("candidate",type=Path);p.add_argument("out",type=Path)
    p.add_argument("--jobs",default=4,type=int)
    p.add_argument("--september-replay",type=Path)
    p.add_argument("--cents",type=float,nargs="+",default=DEFAULT_CENTS,
                   help="Positive magnitudes; run each in both directions (default: 0.1 0.5 1 2 5 7 10 25)")
    a=p.parse_args()
    if any(not math.isfinite(c) or not 0<c<=100 for c in a.cents):
        p.error("--cents magnitudes must be within (0, 100]")
    a.out.mkdir(parents=True,exist_ok=True)
    if any((a.out/n).exists() for n in ("paired-shift.csv","paired-shift.json")):
        p.error("output already contains a benchmark run; choose a new directory")
    exe={"baseline":a.baseline.resolve(),"candidate":a.candidate.resolve()}
    if a.september_replay:
        exe["september"]=a.september_replay.resolve()
    shifts={}
    for c in sorted({s*v for v in a.cents for s in (-1,1)}):
        ratio=resampling_ratio(c)
        m=max(ratio.numerator,ratio.denominator)
        # Same Kaiser low-pass as SciPy's default window-based constructor, cached per ratio.
        shifts[c]=(ratio,firwin(20*m+1,1/m,window=("kaiser",9.0)))
    with zipfile.ZipFile(a.idmt_zip) as z,ThreadPoolExecutor(a.jobs) as pool:
        names=sorted(n for n in z.namelist() if "/dataset1/" in n and n.endswith(".xml") and "Chords" not in n)
        assert len(names)==312
        rows=[r for rs in pool.map(lambda n:one(z,n,exe,shifts),names) for r in rs]
    with (a.out/"paired-shift.csv").open("w",newline="") as f:
        w=csv.DictWriter(f,rows[0].keys(),lineterminator="\n");w.writeheader();w.writerows(rows)
    groups=defaultdict(list)
    for r in rows:groups[r["version"],r["stage"],r["shift"]].append(r)
    summary={}
    for (v,s,c),group in groups.items():
        arr=np.array([r["error"] for r in group if r["error"] is not None])
        ab=np.abs(arr)
        summary[f"{v}/{s}/{c}"]=dict(pairs=len(group),valid=len(arr),
          bias=float(np.mean(arr)) if len(arr) else None,
          mae=float(np.mean(ab)) if len(arr) else None,
          median_p95_max_abs=np.percentile(ab,[50,95,100]).tolist() if len(arr) else None,
          within_1c=int((ab<=1).sum()),
          any_off_nominal=sum(r["off_nominal_note"] is True for r in group))
    (a.out/"paired-shift.json").write_text(json.dumps(summary,indent=2,allow_nan=False)+"\n")

if __name__=="__main__":main()
