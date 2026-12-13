"""Compare raw and temporal on the identical eligible frames, including wrong-name bursts."""
from collections import Counter,defaultdict
import csv,gzip,json,sys,zipfile
from pathlib import Path
import acoustic as ac

before,after=map(Path,sys.argv[1:])
counts=defaultdict(Counter)
with zipfile.ZipFile('annotation.zip') as z:
    for n in sorted(z.namelist()):
        clip=Path(n).stem
        if not n.endswith("_comp.jams") or clip in ac.EXCLUDE:continue
        ann=json.loads(z.read(n))["annotations"]
        def load(p):
            with gzip.open(p/"frames"/(clip+".csv.gz"),'rt') as f:
                return [r for r in ac.chord_rows(ann,csv.DictReader(f),clip) if r[2][1]]
        a,b=load(before),load(after)
        assert len(a)==len(b)
        for i,(x,y) in enumerate(zip(a,b)):
            assert x[:3]==y[:3] and x[5]==y[5] and bool(x[3])==bool(y[3])
            lanes=["pooled","validation_04_05" if clip[:2]>="04" else "dev_00_03"]
            if x[5]:lanes.append("complete_triads")
            for key in lanes:
                c=counts[key]
                c['eligible']+=1
                if x[3]!=y[3]:
                    c['changed']+=1
                    c['wrong_to_right' if y[3]==x[2] else 'right_to_wrong' if x[3]==x[2] else "wrong_to_wrong"]+=1
                if i>0 and i+1<len(a) and a[i-1][:2]==a[i+1][:2]==x[:2] and a[i-1][3] and a[i+1][3] and x[3]:
                    c['named_triples']+=1
                    for label,rows in [('raw',a),('display',b)]:
                        if rows[i][3] not in (rows[i-1][3],rows[i+1][3]):
                            c[label+('_isolated_correct' if rows[i][3]==x[2] else '_isolated_wrong')]+=1
assert counts['pooled']['eligible']==36577 and counts['complete_triads']['eligible']==10918
assert counts['pooled']['wrong_to_right']-counts['pooled']['right_to_wrong']==15210-14786
Path("temporal-delta.json").write_text(json.dumps(counts,indent=2,sort_keys=True)+'\n')
