#!/usr/bin/env python3
"""Paired PCM replay: an octave correction may change only held presentation."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import csv
import io
import json
import subprocess
import tempfile
from pathlib import Path

import numpy as np

RATES=(44100,48000)
FREQUENCIES=(82.40689,110,146.83238,195.99772,246.94165,329.62756)

def trial(args):
    before,after,i=args
    rng=np.random.default_rng(918047+i)
    rate=RATES[(i//6)%2]
    f=FREQUENCIES[i%6]*2**(rng.uniform(-14,14)/1200)
    kind=("upper","weak-lower","lower")[(i//12)%3]
    pause=(.12,.55,1.75)[i//36]
    t=np.arange(round(3.7*rate))/rate
    u=np.maximum(0,t-.18)
    odd=0 if kind=="upper" else rng.uniform(.025,.085) if kind=="weak-lower" else .65
    p=rng.uniform(-np.pi,np.pi,8)
    signal=sum(amp*np.sin(2*np.pi*f*k*u+p[k-1])*np.exp(-u/(.65+.02*k))
               for k,amp in [(1,odd),(2,1.),(3,.4*odd),(4,.52),(5,.22*odd),(6,.22)])
    signal+=rng.uniform(.31,.58)*np.sin(2*np.pi*f*(.76,.89,1.11,1.24)[i%4]*u+p[7])*np.exp(-u/.6)
    off=(.75,.82,.90)[i%3]
    y=.12*signal*np.minimum(1,u/.008)*np.clip((off-t)/.018,0,1)
    # Play a genuine octave switch after the release, from both short and
    # expired holds. The second note's harmonic structure is not ambiguous.
    v=np.maximum(0,t-(off+pause))
    g=f if kind=="upper" else 2*f
    y+=.16*(np.sin(2*np.pi*g*v)+.42*np.sin(4*np.pi*g*v)+.26*np.sin(6*np.pi*g*v))*np.minimum(1,v/.012)*np.exp(-v/.42)
    y+=rng.normal(0,.00007,len(t))
    with tempfile.TemporaryDirectory() as d:
        path=Path(d)/"clip.f32"
        y.astype("<f4").tofile(path)
        def replay(exe):
            data=subprocess.check_output([str(exe),str(path),str(rate),"chromatic"],text=True)
            return csv.DictReader(io.StringIO(data))
        result=Counter()
        last=[]
        for a,b in zip(replay(before),replay(after),strict=True):
            assert all(a[k]==b[k] for k in ("time","raw_hz","held","rms","gate","clarity")), (i,a,b)
            assert bool(a["stable_hz"])==bool(b["stable_hz"]), (i,a,b)
            if a["held"]=="0":
                assert a==b,(i,a,b)
                last=(last+[a["stable_hz"]])[-2:]
                result["fresh_or_blank_checked"]+=1
            else:
                result["held_checked"]+=1
                if a!=b:
                    assert last and b["stable_hz"] in last,(i,a,b,last)
                    tm=float(a["time"])
                    reference=g if tm >= off+pause+.12 else (2*f if kind=="upper" else f)
                    def good(field):
                        return abs(1200*np.log2(float(field)/reference)) <= 50
                    if good(a["stable_hz"]) and not good(b["stable_hz"]):
                        result["new_wrong_holds"]+=1
                    if not good(a["stable_hz"]) and good(b["stable_hz"]):
                        result["formerly_wrong_holds_fixed"]+=1
                    result["corrected_holds"]+=1
        if result["corrected_holds"]: result["clips_with_corrected_holds"]+=1
        return result
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("before",type=lambda x:Path(x).resolve())
    p.add_argument("after",type=lambda x:Path(x).resolve())
    p.add_argument("result",type=Path)
    a=p.parse_args()
    with ThreadPoolExecutor(4) as pool:
        counts=sum(pool.map(trial,[(a.before,a.after,i) for i in range(108)]),Counter())
    assert counts["corrected_holds"]>0,"The handoff guard was never exercised"
    assert not counts["new_wrong_holds"],counts
    a.result.write_text(json.dumps(dict(clips=108,**counts),indent=2,sort_keys=True)+"\n")

if __name__=="__main__":
    main()
