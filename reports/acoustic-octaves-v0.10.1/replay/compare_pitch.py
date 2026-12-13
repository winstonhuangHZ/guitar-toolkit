"""Compare aligned fresh/stable and raw on all eligible frames (including new errors).
A held result is never a correct hit. All pitch distances use contours, not nominal MIDI.
"""
import csv,gzip,json,math,sys,zipfile
from pathlib import Path
from collections import Counter,defaultdict
import numpy as np
from eligible import all_data,octave,write

def status(r,stage="stable"):
    e=r[stage+"_err"]
    if e is None:return "held" if stage=="stable" and r["held"] else "blank"
    if abs(e)<=5:return "within5"
    if abs(e)<=50:return "within50_other"
    if octave(e):return "octave"
    return "other_miss"

def ok(r):return status(r) in ("within5","within50_other")

def stats(rows,stage="stable"):
    e=[abs(r[stage+"_err"]) for r in rows if r[stage+"_err"] is not None]
    return dict(frames=len(rows),fresh=len(e),held=sum(status(r,stage)=="held" for r in rows),
                blank=sum(status(r,stage)=="blank" for r in rows),within5=sum(x<=5 for x in e),
                within50=sum(x<=50 for x in e),octaves=sum(octave(x) for x in e),
                over200=sum(x>200 for x in e),over1250=sum(x>1250 for x in e),
                median_p90_p95_p99_max_abs_cents=np.percentile(e,[50,90,95,99,100]).tolist() if e else [])

def subset(pairs):
    before,after=zip(*pairs)
    a,b=map(stats,(before,after))
    original_events={r['event'] for r in before if r["direction"]}
    new_events={r['event'] for r in after if r["direction"]}
    hit_events=[{r['event'] for r in rr if ok(r)} for rr in (before,after)]
    old,new=hit_events
    cohort=defaultdict(Counter)
    for r,s in pairs:
        cohort["stable"][status(r)+"_to_"+status(s)]+=1
        cohort["raw"][status(r,"raw")+"_to_"+status(s,"raw")]+=1
        if r["direction"]:cohort[r["direction"]][status(s)]+=1
    return dict(before=a,after=b,raw_before=stats(before,"raw"),raw_after=stats(after,"raw"),
                flow=cohort, notes=len({r["event"] for r in before}),notes_ever_correct=[len(old),len(new)],
                notes_losing_last_hit=len(old-new), notes_gaining_first_hit=len(new-old),
                affected_octave_events=[len(original_events),len(new_events)],
                cleared_events=len(original_events-new_events),new_events=len(new_events-original_events),
                introduced_octave_frames=sum(bool(s["direction"]) and not r["direction"] for r,s in pairs),
                lost_50=sum(ok(r) and not ok(s) for r,s in pairs),gained_50=sum(not ok(r) and ok(s) for r,s in pairs),
                lost_5=sum(status(r)=="within5" and status(s)!="within5" for r,s in pairs),
                gained_5=sum(status(r)!="within5" and status(s)=="within5" for r,s in pairs),
                changed_raw_hz=sum(r['raw_hz']!=s['raw_hz'] for r,s in pairs),
                changed_stable_or_held=sum((r["stable_hz"],r["held"])!=(s["stable_hz"],s["held"]) for r,s in pairs),
                gates={field:(b[field]-a[field])>=-.005*len(pairs) for field in ("fresh","within5")})

def switches(pairs):
    by=defaultdict(list)
    for a,b in pairs:by[a["event"]].append((a,b))
    counts=defaultdict(Counter)
    with zipfile.ZipFile("annotation.zip") as z:
        for n in sorted(z.namelist()):
            if not n.endswith('_solo.jams'):continue
            ann=json.loads(z.read(n))['annotations']
            notes=sorted((r["time"],r["time"]+r["duration"],int(a["annotation_metadata"]["data_source"]),idx) for a in ann if a["namespace"]=="note_midi" for idx,r in enumerate(a["data"]))
            def key(a):return f"{Path(n).stem}:{6-a[2]}:{a[3]}"
            for pre,new in zip(notes,notes[1:]):
                if not -.05<=new[0]-pre[1]<=.25 or key(pre) not in by or key(new) not in by:continue
                segment=by[key(new)]
                prompt=[p for p in segment if p[0]["time"]<=new[0]+.25]
                if not prompt:continue
                gap=round(12*math.log2(segment[0][0]["ref_hz"]/by[key(pre)][-1][0]["ref_hz"]))
                if not gap:continue
                groups=(["all","up" if gap>0 else "down"] if abs(gap)>=5 else
                        ["one_or_two" if abs(gap)<=2 else "three_or_four"])
                if abs(gap)==12:groups.append("octaves")
                for group in groups:
                    c=counts[group]
                    c["events"]+=1
                    def lock(j):
                        return next((round(1000*(v[j]["time"]-new[0]),3) for u,v in zip(segment,segment[1:])
                                     if v[j]["time"]-u[j]["time"]<=.050001 and ok(u[j]) and ok(v[j])),None)
                    for tag,i in [("old",0),("new",1)]:
                        first=lock(i)
                        c[tag+"_locked_by350ms"]+=first is not None and first<=350
                        c[tag+"_locked_by700ms"]+=first is not None and first<=700
                    for label,rows in [("by250ms",prompt),("ever",segment)]:
                        a,b=[any(ok(p[j]) for p in rows) for j in (0,1)]
                        c["old_"+label]+=a;c["new_"+label]+=b
                        c["lost_"+label]+=a and not b;c["gained_"+label]+=b and not a
    return counts

def isolated(a,b):
    def load(p):
        with gzip.open(p/'fretboard.csv.gz','rt') as f:return list(csv.DictReader(f))
    x,y=map(load,(a,b))
    assert len(x)==len(y)==6800
    counts=defaultdict(Counter)
    for r,s in zip(x,y):
        assert all(r[k]==s[k] for k in ('source','string','fret','mode','time','phase'))
        c=counts[r["mode"]+"_"+r["phase"]]
        c["frames"]+=1
        for label,t in (("old",r),("new",s)):
            for k in ("matched","octave","held"):
                c[label+"_"+k]+=int(t[k])
                if k!='held': c[label+"_fresh_"+k]+=int(t[k])*(1-int(t["held"]))
            c[label+"_fresh"]+=int(bool(t["stable"]) and t["held"]=="0")
        c["changed_stable_or_held"]+=(r["stable"],r["held"])!=(s["stable"],s["held"])
        c["lost_fresh_match"]+=r["matched"]=="1" and r["held"]=="0" and not(s["matched"]=="1" and s["held"]=="0")
    return counts

def joined(a,b):
    def load(p):
        with open(p/'joined.csv') as f:return list(csv.DictReader(f))
    x,y=map(load,(a,b))
    assert len(x)==len(y)==36
    counts=defaultdict(Counter)
    for r,s in zip(x,y):
        assert all(r[k]==s[k] for k in ('source','string','from_fret','to_fret'))
        for group in ('all','up' if r["from_fret"]=='0' else 'down'):
            c=counts[group]
            c["clips"]+=1
            for key in ('previous_acquired','by150','by250','lock350','lock1000','hits_150_to_750',
                        'held_150_to_750','stale_150_to_750'):
                c["old_"+key]+=int(r[key]);c["new_"+key]+=int(s[key])
            for key in ('by250','lock350','lock1000'):
                c["lost_"+key]+=r[key]=='1' and s[key]=='0'
                c["gained_"+key]+=r[key]=='0' and s[key]=='1'
    return counts

def main(a,b,dest):
    old,new=all_data(a),all_data(b)
    assert len(old)==len(new)==27108 and stats(old)['octaves']==270
    pairs=list(zip(old,new))
    details=[]
    for r,s in pairs:
        assert all(r[k]==s[k] for k in ('clip','time','event','ref_hz'))
        if r['direction'] or s['direction'] or any(r[k]!=s[k] for k in ('stable_hz','held','raw_hz')):
            details.append(dict(clip=r['clip'],time=r['time'],event=r["event"],
                                before=status(r),after=status(s),
                                old_direction=r['direction'],new_direction=s['direction'],
                                old_raw_hz=r["raw_hz"],new_raw_hz=s["raw_hz"],
                                old_stable_hz=r["stable_hz"],new_stable_hz=s["stable_hz"],
                                old_error_cents=r["stable_err"],new_error_cents=s["stable_err"]))
    dest.mkdir(exist_ok=True)
    write(dest/"paired.csv",details)
    score={"all":subset(pairs),"validation":subset([p for p in pairs if p[0]["player"]>="04"]),
           "dev":subset([p for p in pairs if p[0]["player"]<"04"]),"transitions":switches(pairs)}
    assert score["validation"]["before"]["octaves"]==126
    score["all"]["gates"]["fewer_octaves"]=score["all"]["after"]["octaves"]<270
    score["validation"]["gates"]["20pct_reduction"]=score["validation"]["after"]["octaves"]<=100
    if (b/"fretboard.csv.gz").exists():score["fretboard"]=isolated(a,b)
    if (b/"joined.csv").exists():score["joined"]=joined(a,b)
    group=defaultdict(Counter)
    for r,s in pairs:
        if r["direction"]:
            group[r["event"]][status(s)]+=1
    score["original_events"]=dict(
        total=len(group),fully_corrected=sum(set(c).issubset({"within5","within50_other"}) for c in group.values()),
        partially_corrected=sum(0<c["within5"]+c["within50_other"]<sum(c.values()) for c in group.values()),
        still_in_band=sum(c["octave"]>0 for c in group.values()),
        no_hits=sum(c["within5"]+c["within50_other"]==0 for c in group.values()))
    (dest/"paired.json").write_text(json.dumps(score,indent=2,sort_keys=True,allow_nan=False)+"\n")
    for name in ("all","validation","dev"):print(name,score[name]["after"],score[name]["gates"])
    print(score["transitions"])

if __name__=="__main__":main(*map(Path,sys.argv[1:]))
