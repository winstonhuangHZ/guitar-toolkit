"""Replay the original Fretboard Notes isolated controls with the precision binary.
This longitudinal report uses nominal note bins, NOT cent-level reference accuracy.
"""
import csv,gzip,io,json,math,subprocess,sys,tempfile
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import pyarrow.parquet as pq
import numpy as np
import replay_io as sup

exe,dest,test,train=map(Path,sys.argv[1:])
jobs=[]
for f in (test,train):
    for r in pq.read_table(f).to_pylist():
        if r["guitar_type"]!="acoustic":continue
        data=r.pop("audio")
        meta=dict(r,name=data["path"])
        jobs.append((meta,data['bytes'],'pitch'))
        if r['fret']==0:jobs.append((meta,data['bytes'],'standard'))
assert len(jobs)==len({(m['source'],m['string_number'],m['fret'],mode) for m,_,mode in jobs})==252

def one(job):
    m,audio,mode=job
    with tempfile.TemporaryDirectory() as tmp:
        tmp=Path(tmp)/'audio.f32'
        pcm=sup.command("ffmpeg","-v","error","-i","pipe:0","-ac","1","-f","f32le","pipe:1",input=audio)
        tmp.write_bytes(pcm)
        block=441
        x=np.frombuffer(pcm,dtype="<f4")
        energy=(x[:len(x)//block*block].reshape(-1,block)**2).mean(axis=1)
        onset=int(np.flatnonzero(energy>=max(energy)*.1**2)[0])*block/44100
        out=sup.command(str(exe.resolve()),str(tmp),"44100","chromatic" if mode=="pitch" else "standard")
        rows=list(csv.DictReader(io.StringIO(out.decode())))
    result=[]
    for r in rows:
        age=float(r["time"])-onset
        if not .15<=age<1.5: continue
        freq=r["stable_hz"]
        err=1200*math.log2(float(freq)/sup.hz(m['midi_number'])) if freq else None
        result.append(dict(source=m["source"],string=m["string_number"],fret=m["fret"],mode=mode,
                           time=r["time"],phase="early" if age<.75 else "late",raw=r["raw_hz"],stable=freq,
                           held=int(r['held']),matched=int(bool(freq) and -50<=err<50),
                           octave=int(bool(freq) and 1150<=abs(err)<1250),target=r["target_midi"]))
    return result

with ThreadPoolExecutor(4) as pool:rows=[r for batch in pool.map(one,jobs) for r in batch]
with gzip.open(dest,'wt',newline="") as f:
    writer=csv.DictWriter(f,fieldnames=list(rows[0]));writer.writeheader();writer.writerows(rows)
for mode in ('pitch','standard'):
    for win in ('early','late'):
        sub=[r for r in rows if (r["mode"],r["phase"])==(mode,win)]
        print(mode,win,len(sub),sum(r['matched'] for r in sub),sum(r['octave'] for r in sub))
