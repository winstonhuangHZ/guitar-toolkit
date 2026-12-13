"""Controlled octave steps spliced from genuine acoustic samples; not performed transitions.
Input: 36 real open and fret-12 test+train samples. Labels are nominal only.
"""
from collections import Counter
from pathlib import Path
import csv,math,sys
import pyarrow.parquet as pq
import numpy as np
import replay_io as p
import replay_io as sup
from eligible import write

def samples(audio):
    pcm=sup.command("ffmpeg","-v","error","-i","pipe:0","-ac","1","-f","f32le","pipe:1",input=audio)
    x=np.frombuffer(pcm,dtype="<f4")
    energy=(x[:len(x)//441*441].reshape(-1,441)**2).mean(axis=1)
    onset=int(np.flatnonzero(energy>=max(energy)*.1**2)[0])*441
    # Keep ~15 ms before the 10 ms onset block, pad at the beginning as necessary.
    w=np.pad(x,(662,0))[onset:onset+44100].copy()
    assert len(w)==44100
    taper=(.5-.5*np.cos(np.linspace(0,np.pi,221))).astype("<f4")
    w[:221]*=taper
    w[-221:]*=taper[::-1]
    return w

def first_hit(rows,target):
    def match(r):
        return r["held"]=="0" and bool(r["stable_hz"]) and -50<=1200*math.log2(float(r["stable_hz"])/sup.hz(target))<50
    return [match(r) for r in rows]

def run(exe,test,train,dest):
    clips={}
    for f in (test,train):
        for r in pq.read_table(f).to_pylist():
            if r["guitar_type"]!="acoustic" or r["fret"] not in (0,12):continue
            key=(r['source'],r['string_number'],r['fret'])
            assert key not in clips
            clips[key]=(samples(r["audio"]["bytes"]),r["midi_number"])
    assert len(clips)==36
    output=[]
    for source,string,fret in sorted(clips):
        x,a=clips[(source,string,fret)]
        y,b=clips[(source,string,12-fret)]
        assert b-a==(12 if fret==0 else -12)
        data=p.replay(np.concatenate((x,y)),"chromatic",{"run":exe.resolve()})["run"]
        assert len(data)==40
        prev=first_hit(data[:20],a)
        current=first_hit(data[20:],b)
        stale=first_hit(data[20:],a)
        t=next((50*(i+1) for i,ok in enumerate(current) if ok),None)
        lock=next((50*(i+2) for i,(left,right) in enumerate(zip(current,current[1:])) if left and right),None)
        output.append(dict(source=source,string=string,from_fret=fret,to_fret=12-fret,
                          previous_acquired=int(any(prev[-5:])),first_ms=t,lock_ms=lock,
                          by150=int(t is not None and t<=150),by250=int(t is not None and t<=250),
                          lock350=int(lock is not None and lock<=350),lock1000=int(lock is not None),
                          hits_150_to_750=sum(current[2:15]),held_150_to_750=sum(r["held"]=="1" for r in data[22:35]),
                          stale_150_to_750=sum(stale[2:15])))
    write(dest,output)
    for group in (0,12):
        print(group,Counter({k:sum(r[k] for r in output if r['from_fret']==group)
                 for k in ('previous_acquired','by150','by250','lock350','lock1000','hits_150_to_750','held_150_to_750','stale_150_to_750')}))

if __name__=="__main__":run(*map(Path,sys.argv[1:]))
