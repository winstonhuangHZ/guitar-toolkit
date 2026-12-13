"""Pair two same-mode chords-only replay runs. Requires compare.py frame dumps,
paired.py and a5194f4 acoustic.py. Run in the verified GuitarSet archive folder.
Usage: python3 acceptance.py older-results newer-results output.json"""
import csv,gzip,json,sys,zipfile
from collections import Counter,defaultdict
from pathlib import Path
import acoustic as ac
import paired

before,after,output=map(Path,sys.argv[1:])
a,b=[json.loads((d/"tracks.json").read_text()) for d in [before,after]]
assert sorted(a)==sorted(b) and len(a)==177
def status(r):
    return "right" if r[2]==r[3] else "wrong" if r[3] else "silent"
out={}
with zipfile.ZipFile('annotation.zip') as z:
    counts=defaultdict(Counter)
    for name in sorted(a):
        ann=json.loads(z.read(name+".jams"))["annotations"]
        def load(d):
            with gzip.open(d/"frames"/(name+".csv.gz"),'rt') as f:
                rows=list(csv.DictReader(f))
                return ([r["time"] for r in rows],[r for r in ac.chord_rows(ann,rows,name) if r[2][1] is not None])
        (tx,x),(ty,y)=load(before),load(after)
        assert tx==ty and len(x)==len(y)
        for r,s in zip(x,y):
            assert r[:3]==s[:3] and r[5]==s[5]
            for key in ["pooled","dev_00_03" if name[:2]<"04" else "validation_04_05"]:
                counts[key][status(r)+"_to_"+status(s)]+=1
for key,names in [("pooled",sorted(a)),("validation_04_05", sorted(n for n in a if n[:2]>="04")),("dev_00_03",sorted(n for n in a if n[:2]<"04"))]:
    q=counts[key]
    pairs=paired.compare(a,b,names)
    exact_a,total,exact_b,total2=pairs['all/exact/frames']['counts']
    named_a,_,named_b,_=pairs['all/reported/frames']['counts']
    assert sum(q.values())==total==total2
    assert sum(v for k,v in q.items() if k.startswith("right_"))==exact_a
    assert sum(v for k,v in q.items() if k.endswith("_right"))==exact_b
    extras={}
    for d,label in [(before,"older"),(after,"newer")]:
        g=json.loads((d/"guards.json").read_text())[key]
        extras[label]={k:v for k,v in g.items() if k not in ['complete','power','all']}
        extras[label].update(probable=g["all"]["evidence"]["probable"], probable_right=g["all"]["probable_exact"])
    out[key]=dict(flow=q, wrong_names=[named_a-exact_a,named_b-exact_b],same_correct_retention=q["right_to_right"]/exact_a, paired=pairs,**extras)
    print(key,q,out[key]['same_correct_retention'],out[key]['wrong_names'],pairs['all/exact/reported'])
output.write_text(json.dumps(out,sort_keys=True,indent=2,allow_nan=False)+'\n')
