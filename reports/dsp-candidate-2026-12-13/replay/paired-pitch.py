"""Whole-track pairing for fresh pitch hits with the same player-stratified bootstrap."""
import csv, gzip, json, sys, zipfile
from pathlib import Path

import numpy as np
import acoustic as ac

folder=Path(sys.argv[1])
tracks={}
with zipfile.ZipFile("annotation.zip") as z:
    for name in sorted(n for n in z.namelist() if n.endswith("_solo.jams")):
        clip=Path(name).stem
        ann=json.loads(z.read(name))['annotations']
        a,b=[list(ac.pitch_rows(ann,csv.DictReader(gzip.open(p/(clip+".csv.gz"),"rt")),clip))
             for p in (Path("baseline/frames"),folder)]
        assert [r[:3] for r in a]==[r[:3] for r in b]
        tracks[clip]=[len(a)]+[sum(r[3] is not None and abs(r[3])<=t for r in arr) for t in (5,10,50) for arr in (a,b)]
assert len(tracks)==180
N=5000
rng=np.random.default_rng(20261213)
score={}
for lane, players in [('all',range(6)),('04_05',range(4,6))]:
    draws=np.zeros((N,7))
    point=np.zeros(7)
    for p in players:
        rows=np.array([r for k,r in tracks.items() if k.startswith(f'{p:02}')])
        assert rows.shape==(30,7)
        draws+=rows[rng.integers(0,len(rows),(N,30))].sum(axis=1)
        point+=rows.sum(axis=0)
    results={}
    for i,t in enumerate((5,10,50)):
        k=2*i+1
        d=100*(draws[:,k+1]-draws[:,k])/draws[:,0]
        results[t]=dict(eligible=int(point[0]),base=int(point[k]),new=int(point[k+1]),
                        delta_pp=100*(point[k+1]-point[k])/point[0],percentile95_pp=np.percentile(d,[2.5,97.5]).tolist())
    score[lane]=results
assert score['all'][5]['base']==12552 and score['all'][5]['new']==json.load((folder/'pitch-guard.json').open())['overall']['within_5']
(folder/"paired-pitch.json").write_text(json.dumps(score,indent=2,allow_nan=False)+"\n")
print(score)
