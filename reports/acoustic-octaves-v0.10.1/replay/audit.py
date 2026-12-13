"""Join release-only decision traces with independent microphone observations.
No period score alone is evidence that a performer played a given pitch.
"""
from collections import Counter
import csv,json,math,sys,zipfile
from pathlib import Path
import numpy as np
import replay_io as p
from eligible import octave,cents,write

def spectrum(pcm,t,low):
    # Matched time support, independent observation: zero-padded Hann local peaks.
    end=round(t*44100)
    x=pcm[end-4096:end].astype(float)
    assert len(x)==4096
    v=np.abs(np.fft.rfft((x-x.mean())*np.hanning(4096),65536))
    f=np.fft.rfftfreq(65536,1/44100)
    pk=np.flatnonzero((v[1:-1]>v[:-2]) & (v[1:-1]>=v[2:]))+1
    pk=pk[(f[pk]>=45)&(f[pk]<4000)]
    max_v=np.max(v[pk])
    relative=20*np.log10(np.maximum(v[pk]/max_v,1e-12))
    # Low hypothesis = reference (up error), reference/2 (down error).
    # Peaks with 6dB local contrast, within ±24dB of the recording's strongest in-band peak.
    hits=[]
    for h in range(1,13):
        fc=h*low
        if fc>=4000:break
        close=np.flatnonzero(np.abs(f[pk]-fc) <= min(.22*low,max(44100/4096,fc*.02)))
        if len(close):
            i=close[np.argmax(v[pk][close])]
            side=max(np.interp(fc+low*np.array([-.5,.5]),f,v))
            if relative[i]>=-24 and v[pk][i]>=2*side:
                hits.append(h)
    order=np.argmax(v[pk])
    return dict(low_hypothesis_hz=round(low,4),strongest_mic_hz=round(f[pk][order],3),
                odd_peaks=sum(h%2==1 for h in hits),even_peaks=sum(h%2==0 for h in hits),
                peak_orders="|".join(map(str,hits)))

def audit(row,trace,pcm):
    ref=float(row["ref_hz"])
    assert all(row[k]==trace[k] for k in ("clip","time","raw_hz","stable_hz","rms","gate","clarity"))
    first,selected,tallest=map(int,(trace["first"],trace["selected"],trace["tallest"]))
    peaks={int(k):float(v) for k,v in (p.split(':') for p in trace['peaks'].split('|'))}
    assert first in peaks and selected in peaks and tallest in peaks
    assert abs(peaks[selected]-float(row["clarity"]))<1e-6
    ref_peaks=[k for k in peaks if abs(cents(44100/k,ref))<=50]
    alt=max(ref_peaks,key=peaks.get) if ref_peaks else None
    ref_status=("no_reference_lag" if not alt else
                "reference_below_85pct" if peaks[alt]<.85*peaks[tallest] else
                "reference_also_qualifies")
    stage="raw_in_band" if octave(float(row["raw_err"])) else "median_crosses_band_edge"
    direction=row["direction"]
    path="double_period_override" if first!=selected else "first_qualifying"
    low=ref if direction=="up" else ref/2
    spec=spectrum(pcm,float(row["time"]),low)
    status=("odd_ladder" if spec["odd_peaks"]>=2 else
            "one_odd_peak" if spec["odd_peaks"] else
            "even_only" if spec["even_peaks"] else "no_qualified_peaks")
    interpretation=("lower_grid_supported" if spec["odd_peaks"]>=2 else "ambiguous")
    return dict(**row,stage=stage,decision=path,first_lag=first,selected_lag=selected,tallest_lag=tallest,
                first_nsdf=peaks[first],tallest_nsdf=peaks[tallest],reference_lag=alt or "",
                reference_nsdf=peaks.get(alt,""),reference_peak_status=ref_status,fine=trace["fine"],
                mic_status=status,acoustic_interpretation=interpretation,**spec)

if __name__=="__main__":
    census,trace,dest=map(Path,sys.argv[1:])
    with trace.open() as f:T={(r['clip'],r['time']):r for r in csv.DictReader(f)}
    with census.open() as f:C=list(csv.DictReader(f))
    rows=[]
    assert len(T)==len(C)==270
    last=None
    with zipfile.ZipFile("audio_mono-mic.zip") as z:
        for r in C:
            if r['clip']!=last:
                last=r['clip']
                pcm=p.pcm(z.read(last+"_mic.wav"))
            rows.append(audit(r,T[(last,r['time'])],pcm))
    counts=Counter((r["direction"],r["decision"],r['reference_peak_status']) for r in rows)
    print(counts)
    print(Counter((r["direction"],r['mic_status']) for r in rows))
    total=Counter(r["event"] for r in rows)
    assert len(total)==116 and len({r["clip"] for r in rows})==77
    for i,r in enumerate(rows):
        r["id"]=i+1
        r["event_errors"]=total[r["event"]]
    write(dest,rows)
