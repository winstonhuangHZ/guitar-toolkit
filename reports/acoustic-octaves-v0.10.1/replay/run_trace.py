"""Obtain baseline pitch-decision trace, checking *every* original output column."""
import csv, gzip, sys, zipfile
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import replay_io as p
from eligible import write

baseline,trace,census,output=map(Path,sys.argv[1:])
with census.open() as f:
    labels=list(csv.DictReader(f))
targets={(row['clip'],row['time']) for row in labels}
clips=sorted(set(n for n,t in targets))
with zipfile.ZipFile("audio_mono-mic.zip") as audio:
    def one(clip):
        with gzip.open(baseline/(clip+'.csv.gz'),'rt') as f:
            exact=list(csv.DictReader(f))
        data=p.replay(p.pcm(audio.read(clip+'_mic.wav')), 'chromatic',{'trace':trace.resolve()})['trace']
        assert len(exact)==len(data)
        for a,b in zip(exact,data):
            assert all(b[k]==v for k,v in a.items()), (clip,a,b)
        return len(data),[dict(clip=clip,**r) for r in data if (clip,r['time']) in targets]
    with ThreadPoolExecutor(4) as pool:
        results=list(pool.map(one,clips))
    rows=[r for n,rr in results for r in rr]
    assert len(rows)==len(labels)
    print('Exact output on',sum(x[0] for x in results),'frames across',len(clips),'clips, writing',len(rows))
    write(output,rows)
