"""Linux single-process replay CPU cost, incl. startup and CSV. Not device timing.
Usage: python3 replay-cost.py metrics.json old-raw old-display new-raw new-display
Requires verified GuitarSet mic archive and a5194f4 acoustic.py on PYTHONPATH."""
import json,resource,sys,zipfile
from pathlib import Path
from collections import Counter
import acoustic as ac

paths=[Path(x).resolve() for x in sys.argv[2:]]
def cpu():
    r=resource.getrusage(resource.RUSAGE_CHILDREN)
    return r.ru_utime+r.ru_stime
with zipfile.ZipFile('audio_mono-mic.zip') as z:
    clips=[min(n for n in z.namelist() if n.startswith(f'{p:02d}_') and n.endswith('_comp_mic.wav') and n[:-8] not in ac.EXCLUDE) for p in range(6)]
    stats=[Counter() for path in paths]
    for n in clips:
        wav=z.read(n)
        for reverse in (False,True):
            indices=list(range(len(paths)))
            if reverse:indices.reverse()
            for i in indices:
                start=cpu()
                data=ac.replay(paths[i],"chord",wav)
                stats[i].update(cpu_s=cpu()-start,frames=data.count('\n')-1,runs=1)
    for stat in stats:
        stat["ms_per_frame"]=1000*stat["cpu_s"]/stat["frames"]
    print(stats)
    Path(sys.argv[1]).write_text(json.dumps(dict(clips=clips,stats=stats),sort_keys=True,indent=2)+'\n')
