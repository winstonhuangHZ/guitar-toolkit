#!/usr/bin/env python3
"""Independent, seeded octave-change stress test for two precision replay binaries.

This test uses known-frequency synthetic strings, not room or microphone measurements.
"""
import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
import io
import itertools
import json
import math
from pathlib import Path
import subprocess
import tempfile
import numpy as np

ON_A, ON_B, OFF_B, DURATION = .30, 1.00, 1.85, 2.40
ROOTS=(30,38,40,50,59)
OVERLAPS=(0.,.040,.090)
LEVELS=(.016,.14)
RATES=(44100,48000)

def hz(midi):
    return 440*2**((midi-69)/12)

def sound(one, two, overlap, level, weak, noise, rate, seed):
    t=np.arange(round(rate*DURATION))/rate
    rng=np.random.default_rng(seed)
    x=np.zeros(len(t))
    for m,on,off in ((one,ON_A,ON_B+overlap),(two,ON_B,OFF_B)):
        mask=(t>=on)&(t<off)
        u=t[mask]-on
        pluck=np.zeros(len(u))
        for n in range(1,10):
            strength=(.08 if n==1 else .28 if n%2 else 1.) if weak else 1.
            pluck+=strength/n**.82*np.sin(2*np.pi*n*hz(m)*u+rng.uniform(0,2*np.pi))*np.exp(-u/(1.30/n**.24))
        pluck*=np.minimum(u/.008,1.)*np.clip((off-t[mask])/.009,0,1)
        pluck*=level/np.max(abs(pluck))
        x[mask]+=pluck
    if noise:
        x+=rng.normal(0,level*.026,len(t)) + level*.018*np.sin(2*np.pi*60*t)
    assert np.max(abs(x)) < 1
    return x.astype("<f4")

def observe(exe, path, rate, mode):
    text=subprocess.check_output([str(exe),str(path),str(rate),mode],text=True)
    return list(csv.DictReader(io.StringIO(text)))

def score(rows, target, start):
    def signed(row):
        hz0=row["stable_hz"]
        if not hz0 or row["held"]!="0":
            return None
        return 1200*math.log2(float(hz0)/hz(target))
    trial=[]
    for row in rows:
        t=float(row["time"])
        if start < t <= min(start+.8,OFF_B if start==ON_B else ON_B):
            trial.append((t,signed(row)))
    steady=[e for t,e in trial if t>=start+.15]
    hits=[a is not None and abs(a)<=50 for _,a in trial]
    acquire=next((round(1000*(trial[i][0]-start)) for i in range(1,len(trial)) if hits[i-1] and hits[i]),None)
    return dict(eligible=len(steady),fresh=sum(e is not None for e in steady),
                within_50=sum(e is not None and abs(e)<=50 for e in steady),
                octave=sum(e is not None and abs(abs(e)-1200)<=50 for e in steady),
                acquired_ms=acquire)

def run(case, executables):
    idx, (root, direction, overlap, level, weak, noise)=case
    rate=RATES[(idx//3)%2]
    one,two=(root,root+12) if direction=="up" else (root+12,root)
    mode="eight" if root==30 else "chromatic"
    with tempfile.TemporaryDirectory() as d:
        wave=Path(d)/"wave.f32"
        sound(one,two,overlap,level,weak,noise,rate,42609+idx).tofile(wave)
        rows=[]
        for tag, exe in executables.items():
            obs=observe(exe,wave,rate,mode)
            for stage,m,start in (("first",one,ON_A),("switch",two,ON_B)):
                rows.append(dict(case=idx,root=root,direction=direction,overlap_ms=round(1000*overlap),peak=level,
                                 weak=int(weak),noise=int(noise),sample_rate=rate,preset=mode,tag=tag,stage=stage,
                                 **score(obs,m,start)))
    return rows

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("baseline",type=lambda s:Path(s).resolve())
    p.add_argument("candidate",type=lambda s:Path(s).resolve())
    p.add_argument("out",type=Path)
    p.add_argument("--jobs",type=int,default=4)
    a=p.parse_args();a.out.mkdir(parents=True)
    cases=enumerate(itertools.product(ROOTS,("up","down"),OVERLAPS,LEVELS,(False,True),(False,True)))
    exe={"baseline":a.baseline,"candidate":a.candidate}
    with ThreadPoolExecutor(a.jobs) as pool:
        rows=[row for part in pool.map(lambda c:run(c,exe),cases) for row in part]
    with (a.out/"switches.csv").open("w",newline="") as f:
        writer=csv.DictWriter(f,rows[0].keys(),lineterminator="\n");writer.writeheader();writer.writerows(rows)
    groups=defaultdict(list)
    for r in rows:
        for d in ("both",r["direction"]): groups[r["tag"],r["stage"],d].append(r)
    summary={}
    for key,data in groups.items():
        timing=[r["acquired_ms"] for r in data if r["acquired_ms"] is not None]
        s={k:sum(r[k] for r in data) for k in ("eligible","fresh","within_50","octave")}
        s.update(cases=len(data),acquired=len(timing),within_250ms=sum(t<=250 for t in timing),
                 p50_p95_ms=np.percentile(timing,[50,95]).tolist() if timing else None)
        summary["/".join(key)]=s
    (a.out/"switches.json").write_text(json.dumps(summary,indent=2,allow_nan=False)+"\n")
    for a,b in (("baseline","candidate"),):
        for d in ("up","down"):
            k=f"/switch/{d}"
            print(d,summary[a+k],summary[b+k])

if __name__=="__main__":
    main()
