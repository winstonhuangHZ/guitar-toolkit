"""Additional 10 Hz acoustic single-note negative control for tracked names.
Run from verified GuitarSet folder with a5194f4 acoustic.py on PYTHONPATH.
Arguments: older-replay newer-replay output.json [jobs]."""
import csv,hashlib,io,json,sys,zipfile
from bisect import bisect_left
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import acoustic as ac

older,newer,output=map(Path,sys.argv[1:4])
for path,md5 in ac.HASHES.items():
    with open(path,'rb') as stream:
        assert hashlib.file_digest(stream, 'md5').hexdigest()==md5
def eligible(ann,t):
    L,R=t-.25,t+.025
    overlap=[(idx,n) for a in ann if a["namespace"]=="note_midi" for idx in [a["annotation_metadata"]["data_source"]]
             for n in a["data"] if n["time"]<R and n["time"]+n["duration"]>L]
    if len(overlap)!=1:return False
    idx,n=overlap[0]
    if n["time"]>L or n["time"]+n["duration"]<R:return False
    data,=[a["data"] for a in ann if a["namespace"]=="pitch_contour" and a["annotation_metadata"]["data_source"]==idx]
    times=data["time"]
    if not times:return False
    k=bisect_left(times,t)
    k=min((i for i in (k-1,k) if 0<=i<len(times)),key=lambda i:abs(times[i]-t))
    return abs(times[k]-t)<=.006 and data["value"][k]["voiced"] and data["value"][k]["frequency"]>0

with zipfile.ZipFile('annotation.zip') as labels, zipfile.ZipFile('audio_mono-mic.zip') as audio:
    paths=sorted(n for n in labels.namelist() if n.endswith("_solo.jams") and n[:2] in ("04","05"))
    assert len(paths)==60
    def one(path):
        ann=json.loads(labels.read(path))["annotations"]
        wav=audio.read(Path(path).stem+"_mic.wav")
        a,b=[list(csv.DictReader(io.StringIO(ac.replay(exe.resolve(),'chord',wav)))) for exe in (older,newer)]
        assert len(a)==len(b)
        c=Counter(clips=1)
        for x,y in zip(a,b):
            assert x["time"]==y["time"]
            if not eligible(ann,float(x["time"])):continue
            c["frames"]+=1
            for key,row in [('older',x),('newer',y)]:
                c[key+"_named"]+=bool(row["chord_root"])
                c[key+"_probable"]+=row["chord_evidence"]=="probable"
                c[key+"_power"]+=row["chord_quality"]=="power"
            c["changed_to_name"]+=bool(y["chord_root"]) and not x["chord_root"]
            c["changed_to_blank"]+=bool(x["chord_root"]) and not y["chord_root"]
        return c
    with ThreadPoolExecutor(int(sys.argv[4]) if len(sys.argv)>4 else 2) as pool:
        total=Counter()
        for counts in pool.map(one,paths):
            total.update(counts)
    print(total)
    output.write_text(json.dumps(total,indent=2,sort_keys=True)+'\n')
