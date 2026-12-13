import argparse
from pathlib import Path
import csv,json,numpy as np
from collections import defaultdict,Counter
parser=argparse.ArgumentParser(description="Score archived synthetic switch rows; optionally cross-check the 58-stem trigger screen.")
here=Path(__file__).resolve().parent
parser.add_argument("--baseline-trials", type=Path, default=here/"checkpoint-trials.txt")
parser.add_argument("--candidate-trials", type=Path, default=here/"refined-trials.txt")
parser.add_argument("--checkpoint-replays", type=Path, help="Folder with 58 *-0b90cbb.csv replays")
parser.add_argument("--trigger-replays", type=Path, help="Folder with fully reprocessed trigger stem CSVs")
parser.add_argument("--annotations", type=Path, help="Folder with MDB *.RESYN.csv annotations")
args=parser.parse_args()
base=args.baseline_trials.read_text().splitlines()
candidate=args.candidate_trials.read_text().splitlines()
assert len(base)==len(candidate)==1320
stats=defaultdict(Counter)
seen=set()
for a,b in zip(base,candidate):
    a,b=a.split(),b.split()
    assert a[:8]==b[:8]
    key=tuple(b[:6] if b[0]=='mod' else b[:2]+b[3:6])
    if key in seen:continue
    seen.add(key)
    group=stats[b[0]]
    group['count']+=1
    group['ok_old']+=a[-1]=='true'
    group['ok_new']+=b[-1]=='true'
    group['added_hold']+=a[9]=='false' and b[9]=='true'
    group['changed_result']+=a!=b
print(json.dumps(stats,indent=2))
if not any((args.checkpoint_replays,args.trigger_replays,args.annotations)):
    raise SystemExit(0)
if not all((args.checkpoint_replays,args.trigger_replays,args.annotations)):
    parser.error("supply all three options for the MDB trigger screen")
new=args.trigger_replays
prev=args.checkpoint_replays
wavs=sorted(prev.glob('*-0b90cbb.csv'))
assert len(wavs)==58
metrics=defaultdict(Counter)
retested=[]
for case,file in enumerate(wavs,1):
    stem=file.name.replace('-0b90cbb.csv','')
    data=list(csv.DictReader(file.open()))
    might=False
    for x,r in zip(data,data[1:]):
        if not x['raw_hz'] or not r['raw_hz'] or float(r['rms'])>=2*float(r['gate']) or float(r['clarity'])>=.95:continue
        ratio=float(x['stable_hz'])/float(r['raw_hz'])
        if round(ratio)>=2 and abs(1200*np.log2(round(ratio)/ratio))<=50:might=True
    if might:
        other=list(csv.DictReader((new/(stem+'.csv')).open()))
        retested.append(case)
        assert len(data)==len(other)
    else:other=data
    ref=np.loadtxt(args.annotations/(stem+'.RESYN.csv'),delimiter=',')[:,1]
    times=np.asarray([float(r['time']) for r in data]); k=np.rint(times*44100/128).astype(int)
    history=np.lib.stride_tricks.sliding_window_view(ref,104)[(k-103).clip(0,len(ref)-104)]
    lo,hi=history.min(axis=1),history.max(axis=1)
    f=ref[k.clip(0,len(ref)-1)]
    eligible=(k<len(ref))&(55<=f)&(f<=1400)
    steady=eligible&(k>=103)&(lo>=55)&(hi<=1400)&(hi<=lo*2**(5/1200))
    overlap=steady&(f>=440*2**(-29/12))&(f<=440*2**(19/12))
    for tag,rows in [('old',data),('candidate',other)]:
        stable=np.asarray([float(r['stable_hz']) if r['stable_hz'] and r['held']=='0' else np.nan for r in rows])
        for cohort,mask in [('all',eligible),('steady',steady),('overlap',overlap)]:
            good=mask&np.isfinite(stable)
            ae=abs(1200*np.log2(stable[good]/f[good]))
            rec=metrics[tag,cohort]
            rec['fresh']+=len(ae)
            for v in [5,50,200,1200]:rec['gt'+str(v)]+=int(np.sum(ae>v))
            rec['max']=max(rec['max'],np.max(ae,initial=0))
print(retested)
for key,counts in metrics.items():print(key,counts)
