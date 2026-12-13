"""Headless PCM transport for the existing PrecisionReplay executable."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import csv, gzip, hashlib, io, json, subprocess, sys, tempfile, wave, zipfile
import numpy as np
import acoustic

def command(*args,**kwargs):
    return subprocess.run(args,check=True,stdout=subprocess.PIPE,**kwargs).stdout

def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)

def pcm(data):
    with wave.open(io.BytesIO(data)) as f:
        assert (f.getnchannels(),f.getframerate(),f.getsampwidth())==(1,44100,2)
        x=np.frombuffer(f.readframes(f.getnframes()),dtype="<i2")
        assert len(x)==f.getnframes()
        return x.astype("<f4")/32768

def replay(samples,mode,executables):
    out={}
    with tempfile.TemporaryDirectory() as d:
        path=Path(d)/"audio.f32"
        samples.tofile(path)
        for tag,exe in executables.items():
            data=command(str(exe),str(path),"44100",mode)
            rows=list(csv.DictReader(io.StringIO(data.decode())))
            assert len(rows)==len(samples)//2205
            out[tag]=rows
    return out

def verify():
    for name,md5 in acoustic.HASHES.items():
        with open(name,'rb') as f:assert hashlib.file_digest(f,'md5').hexdigest()==md5
    for name,digest in [('test','12d87ef3629a6a48408c5fcce5bff98ac7c840326ba0f634947d59c9f5582472'),
                      ('train','86ac522303251f2a5d77376261c23bf1af09b3c69183ad365b105cd230354add')]:
        with open('fretboard-'+name+'.parquet','rb') as f:
            assert hashlib.file_digest(f,'sha256').hexdigest()==digest

def run(exe,dest,jobs):
    dest.mkdir(exist_ok=True)
    with zipfile.ZipFile("annotation.zip") as z,zipfile.ZipFile("audio_mono-mic.zip") as audio:
        names=sorted([Path(n).stem for n in z.namelist() if n.endswith('_solo.jams')],
                     key=lambda name:(name[:2]<'04',name))
        assert len(names)==len(set(names))==180
        def one(n):
            data=replay(pcm(audio.read(n+'_mic.wav')),'chromatic',{'run':exe.resolve()})['run']
            with gzip.open(dest/(n+'.csv.gz'),'wt',newline="") as f:
                w=csv.DictWriter(f,fieldnames=list(data[0]));w.writeheader();w.writerows(data)
            ann=json.loads(z.read(n+'.jams'))['annotations']
            return list(acoustic.pitch_rows(ann,data,n))
        rows=[]
        with ThreadPoolExecutor(jobs) as pool:
            for i,chunk in enumerate(pool.map(one,names),1):
                rows.extend(chunk)
                if i in (60,180):print(i,acoustic.pitch_stats(rows),flush=True)
        assert len(rows)==27108

if __name__=="__main__":
    verify()
    if len(sys.argv)>1:run(Path(sys.argv[1]),Path(sys.argv[2]),int(sys.argv[3]))
