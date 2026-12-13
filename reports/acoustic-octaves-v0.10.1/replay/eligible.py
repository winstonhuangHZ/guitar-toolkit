"""Match GuitarSet 1.1.0 chromatic eligibility exactly against the frozen scorer."""
import csv, gzip, json, math, zipfile
from bisect import bisect_left
from pathlib import Path
import acoustic as ac

def cents(f, ref):
    return 1200*math.log2(float(f)/ref) if f else None

def octave(error):
    return error is not None and abs(abs(error)-1200)<=50

def frame_data(clip, ann, folder):
    with gzip.open(folder/(clip+".csv.gz"),"rt") as file:
        frames=list(csv.DictReader(file))
    contour={int(a["annotation_metadata"]["data_source"]):a["data"] for a in ann if a["namespace"]=="pitch_contour"}
    notes=[(n["time"],n["time"]+n["duration"],int(a["annotation_metadata"]["data_source"]),idx,n["value"])
           for a in ann if a["namespace"]=="note_midi" for idx,n in enumerate(a["data"])]
    eligible=[]
    check=[]
    for pos,row in enumerate(frames):
        t=float(row["time"])
        assert abs(t-(pos+1)*.05)<1e-7
        left,right=t-.150,t+.025
        overlap=[n for n in notes if n[0]<right and n[1]>left]
        if len(overlap)!=1:continue
        start,end,string,idx,midi=overlap[0]
        if start>left or end<right:continue
        times=contour[string]["time"]
        if not times:continue
        i=bisect_left(times,t)
        j=min((k for k in (i-1,i) if 0<=k<len(times)),key=lambda k:abs(times[k]-t))
        point=contour[string]["value"][j]
        if abs(times[j]-t)>.006 or not point["voiced"] or point["frequency"]<=0: continue
        ref=point["frequency"]
        held=int(row["held"])
        error=cents(row["stable_hz"],ref) if not held else None
        raw=cents(row["raw_hz"],ref)
        event=f"{clip}:{6-string}:{idx}"
        check.append((clip,6-string,idx,error,bool(held),float(row["rms"])<float(row["gate"])))
        eligible.append(dict(clip=clip,time=t,player=clip[:2],string=6-string,note_index=idx,event=event,
            onset=start,offset=end,note_midi=midi,ref_hz=ref,ref_time=times[j],raw_hz=row["raw_hz"],
            stable_hz=row["stable_hz"],held=held,raw_err=raw,stable_err=error,gate=row["gate"],rms=row["rms"],
            clarity=row["clarity"],direction="up" if octave(error) and error>0 else "down" if octave(error) else "",
            previous_hz=frames[pos-1]["stable_hz"] if pos else "",previous_held=frames[pos-1]["held"] if pos else ""))
    assert check==list(ac.pitch_rows(ann,frames,clip))
    return eligible

def all_data(folder,dev=False):
    with zipfile.ZipFile("annotation.zip") as z:
        names=sorted(n for n in z.namelist() if n.endswith("_solo.jams") and (not dev or n[:2]<"04"))
        assert len(names)==(120 if dev else 180)
        return [r for n in names for r in frame_data(Path(n).stem,json.loads(z.read(n))["annotations"],Path(folder))]

def write(path,rows):
    with open(path,"w",newline="") as f:
        out=csv.DictWriter(f,fieldnames=list(rows[0]),lineterminator="\n")
        out.writeheader();out.writerows(rows)

if __name__=="__main__":
    import sys
    from collections import Counter
    rows=all_data(sys.argv[1])
    errs=[r for r in rows if r["direction"]]
    print(len(rows),len(errs),len(set(r["event"] for r in errs)),Counter((r["player"],r["direction"]) for r in errs))
    write(sys.argv[2]+"/dev.csv",[r for r in errs if r["player"]<"04"])
    write(sys.argv[2]+"/census.csv",errs)
