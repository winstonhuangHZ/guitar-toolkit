"""Check mic support and contour continuity only on newly introduced octave-error rows."""
from pathlib import Path
import csv, json, sys, zipfile
import numpy as np
from eligible import frame_data
from replay_io import pcm

def peaks(samples):
    x=samples.astype(float)
    m=np.abs(np.fft.rfft((x-x.mean())*np.hanning(len(x)),65536))
    f=np.fft.rfftfreq(65536,1/44100)
    peaks=np.flatnonzero((m[1:-1]>m[:-2]) & (m[1:-1]>=m[2:]))+1
    peaks=peaks[(f[peaks]>=45)&(f[peaks]<4000)]
    ordered=sorted(peaks,key=lambda i:-m[i])[:8]
    return [[round(float(f[i]),2),round(float(20*np.log10(m[i]/m[ordered[0]])),2)] for i in ordered]

if __name__=="__main__":
    folder,out=map(Path,sys.argv[1:])
    data=[]
    with (folder/'paired.csv').open() as file,zipfile.ZipFile('annotation.zip') as z,zipfile.ZipFile('audio_mono-mic.zip') as audio:
        for case in csv.DictReader(file):
            if case['old_direction'] or not case['new_direction']:continue
            clip,t=case['clip'],float(case['time'])
            ann=json.loads(z.read(clip+'.jams'))['annotations']
            rows=[r for r in frame_data(clip,ann,folder) if r['event']==case['event']]
            r,=[r for r in rows if r['time']==t]
            x=pcm(audio.read(clip+'_mic.wav'))
            n=round(t*44100)
            context=[round(s['ref_hz'],3) for s in rows if abs(s['time']-t)<=.251]
            data.append(dict(event=case['event'],time=t,new_hz=float(r['stable_hz']),ref_hz=r['ref_hz'],
                             eligible_ref_hz_within_250ms=context,
                             peaks_hz_relative_db={w:peaks(x[n-w:n]) for w in (4096,6615)}))
    out.write_text(json.dumps(data,indent=2,sort_keys=True)+'\n')
