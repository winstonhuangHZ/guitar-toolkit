"""Deterministic paired attack→abrupt tail audit; generated signals, not prevalence."""
import csv, hashlib, io, json, math, subprocess, sys, tempfile
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import numpy as np

base, chosen, targetdir=map(lambda p:Path(p).resolve(),sys.argv[1:])
HIGHS=(82.406889,110,146.832384,195.997718,246.941651,329.627557)
def case(i):
    rng=np.random.default_rng(681703+i)
    f=HIGHS[i%6]*2**(rng.uniform(-31,31)/1200)
    rate=(44100,48000)[(i//6)%2]
    kind=("upper","weak-lower","ordinary-lower")[(i//12)%3]
    cut=(.77,.82,.87)[i//36]
    flag=kind=="upper"
    odd=0 if flag else rng.uniform(.023,.09) if kind=="weak-lower" else .58
    target=f*(2 if flag else 1)
    t=np.arange(round(rate*1.45))/rate
    wt=np.maximum(t-.15,0)
    phase=rng.uniform(-np.pi,np.pi,8)
    a=lambda n,level: level*np.sin(2*np.pi*f*n*wt+phase[n-1])*np.exp(-wt/(.62+n*.015))
    x=sum(a(n,v) for n,v in [(1,odd),(2,1.),(3,.40*odd),(4,.52),(5,.21*odd),(6,.22)])
    x+=rng.uniform(.34,.58)*np.sin(2*np.pi*f*(.76,.89,1.11,1.24)[i%4]*wt+phase[7])*np.exp(-wt/.63)
    fade=np.clip((cut-t)/.018,0,1)*np.clip(wt/.008,0,1)
    y=(x*.12*fade+rng.normal(0,.00006,len(t))).astype("<f4")
    ret=[]
    with tempfile.TemporaryDirectory() as td:
        p=Path(td)/"samples.f32"; y.tofile(p)
        outs=[]
        for b in (base,chosen):
            pxy=subprocess.run([str(b),str(p),str(rate),"chromatic"],check=True,capture_output=True,text=True)
            outs.append(list(csv.DictReader(io.StringIO(pxy.stdout))))
        assert len(outs[0])==len(outs[1])
        stages=["raw_hz","rms","gate","clarity"]
        for a,b in zip(*outs,strict=True):
            assert all(a[k]==b[k] for k in ("time",*stages))
            ms=round(float(a["time"])*1000); tail=ms>=round((cut+.07)*1000)
            def classify(r):
                held=r["held"]=="1"
                pitch=float(r["stable_hz"]) if r["stable_hz"] else None
                if not pitch:return "blank"
                cents=abs(1200*math.log2(pitch/target))
                return ("held_" if held else "fresh_")+("right" if cents<=50 else "octave" if abs(cents-1200)<=50 else "other")
            if .40<=float(a["time"])<=cut+.35:
                ret.append(dict(case=i,kind=kind,sample_rate=rate,root_hz=f,odd=odd,cut=cut,time_ms=ms,after_tail=int(tail),base=classify(a),candidate=classify(b)))
    return ret
with ThreadPoolExecutor(4) as p: rows=[x for rs in p.map(case,range(108)) for x in rs]
targetdir.mkdir(parents=True,exist_ok=True)
with (targetdir/"hold-audit.csv").open("w",newline="") as f:
    w=csv.DictWriter(f,list(rows[0]));w.writeheader();w.writerows(rows)
result={}
for kind in ("upper","weak-lower","ordinary-lower"):
    subset=[r for r in rows if r["kind"]==kind]
    changes=Counter(r["base"]+"→"+r["candidate"] for r in subset if r["base"]!=r["candidate"])
    wins=[r for r in subset if r["base"]!="fresh_right" and r["candidate"]=="fresh_right"]
    lost=[r for r in subset if r["base"]=="fresh_right" and r["candidate"]!="fresh_right"]
    tails={(r["case"],r["time_ms"]) for r in subset if r["candidate"]=="held_octave" and any(q["case"]==r["case"] and q["time_ms"]<r["time_ms"]<=q["time_ms"]+200 for q in wins)}
    result[kind]=dict(gains=len(wins),losses=len(lost),held_octave_after_corrected_pitch=len(tails),cases_with_held_octave_after_correction=len({i for i,_ in tails}),changes=changes)
(targetdir/"hold-audit.json").write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
