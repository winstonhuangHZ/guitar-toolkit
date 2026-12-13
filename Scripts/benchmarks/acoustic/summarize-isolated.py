import sys, json, csv, statistics as st
from collections import defaultdict
from pathlib import Path
root=Path(sys.argv[1]); d=json.loads((root/'results.json').read_text())
def pct(a,b): return f'{100*a/b:.1f}%' if b else 'n/a'
def median(xs): return round(st.median(xs),2) if xs else None
def bar(a,n): return f'{a}/{n} ({pct(a,n)})'
for mode in ('pitch','standard'):
 pitch=[r for r in d['pitch'] if r['mode']==mode]
 print(mode)
 for name in ('all','deb','eqm','eqm2'):
  subset=[r for r in pitch if name=='all' or r['source']==name]
  for phase in ('early','late'):
   total=sum(r[phase] for r in subset)
   raw=sum(r[phase+'_raw_hz_correct'] for r in subset)
   s=sum(r[phase+'_stable_hz_correct'] for r in subset)
   vox=sum(r[phase+'_stable_hz_voiced'] for r in subset)
   octaves=sum(r[phase+'_stable_hz_octave'] for r in subset)
   clips=sum(2*r[phase+'_stable_hz_correct']>r[phase] for r in subset)
   errors=[abs(r[phase+'_stable_hz_median_nominal_cents']) for r in subset if r[phase+'_stable_hz_median_nominal_cents'] is not None]
   print(name,phase,'nclip',len(subset),'raw',bar(raw,total),'stable',bar(s,total),'voiced',bar(vox,total),'octave',octaves,'clip majority',bar(clips,len(subset)),'median abs clip nominal cents',median(errors), 'targets',bar(sum(r.get(phase+'_target_correct',0) for r in subset),total) if mode=='standard' else '')
 print('by string')
 for i in range(6,0,-1):
  sub=[r for r in pitch if r['string']==i]
  print(i,len(sub),'early',bar(sum(r['early_stable_hz_correct'] for r in sub),sum(r['early'] for r in sub)),'late',bar(sum(r['late_stable_hz_correct'] for r in sub),sum(r['late'] for r in sub)))
 print('nonmajority early (max 24):')
 for r in [r for r in pitch if 2*r['early_stable_hz_correct']<=r['early']][:24]:
  print(r['name'],r['note'],r['early_stable_hz_correct'],r['early'],r['early_stable_hz_median_nominal_cents'])
print('GADA')
for r in d['chord']: print(r)
print('Total exact',bar(sum(r['exact'] for r in d['chord']),sum(r['frames'] for r in d['chord'])))
print('Total coverage',bar(sum(r['voiced'] for r in d['chord']),sum(r['frames'] for r in d['chord'])))
print('Clip majority',bar(sum(r['majority'] for r in d['chord']),len(d['chord'])))
with (root/'isolated-pitch.csv').open('w') as f:
 writer=csv.DictWriter(f,list(dict.fromkeys(k for r in d['pitch'] for k in r)))
 writer.writeheader(); writer.writerows(d['pitch'])
with (root/'isolated-chords.csv').open('w') as f:
 writer=csv.DictWriter(f,d['chord'][0].keys())
 writer.writeheader(); writer.writerows(dict(r,predictions=json.dumps(r['predictions']),evidence=json.dumps(r['evidence'])) for r in d['chord'])
