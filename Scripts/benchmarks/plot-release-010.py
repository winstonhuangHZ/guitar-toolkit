#!/usr/bin/env python3
"""Generate the changelog figure from the archived decoder counts (stdlib only)."""
import argparse
from html import escape
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
R = ROOT / "reports/dsp-candidate-2026-12-13"

def load(path):
    return json.loads(path.read_text())

def pct(a,b):
    return 100*a/b

def chord_data():
    cohorts=("baseline-september","baseline-v0.9.0","refinement/chords-display")
    chord=[load(R/d/"guitarset.json") for d in cohorts]
    external=[load(R/d/"idmt-chords.json")["triads"] for d in cohorts]
    return [
        ("Acoustic accompaniment","GuitarSet · 36,577 mapped frames",
          [pct(x["chord"]["exact"], x["chord"]["frames"]) for x in chord]),
        ("Complete acoustic triads","GuitarSet · 10,918 frames",
          [pct(x["chord_complete_triads"]["exact"], x["chord_complete_triads"]["frames"]) for x in chord]),
        ("Isolated electric chords","IDMT · 880 frames across 88 clips",
          [pct(x["exact"],x["frames"]) for x in external]),
    ]

def octave_data():
    historical=load(R/"baseline-v0.9.0/paired-historical-idmt.json")
    final=load(R/"release-v0.10.0-idmt.json")
    gs=[load(R/d/"guitarset.json")["pitch"] for d in ("baseline-september","baseline-v0.9.0")]
    gs.append(load(R/"release-v0.10.0-pitch.json")["overall"])
    groups=[
        ("Sustained acoustic notes","GuitarSet · 27,108 eligible frames",
         [pct(x["octave_pm50"],x["frames"]) for x in gs]),
    ]
    for phase,label,desc in (
      ("steady","Steady electric notes","IDMT · 3,943 eligible frames"),
      ("decay","Decaying electric notes","IDMT · 7,246 eligible frames")):
        reuse=[historical[f"{key}/chromatic/{phase}/stable"] for key in ("255e1a2","v0.9.0")]
        key=next(k for k in final if k.endswith(f"/chromatic/{phase}/stable"))
        reuse.append(final[key])
        groups.append((label,desc,[pct(x["octave"],x["eligible"]) for x in reuse]))
    return groups

def figure(groups, title, subtitle, footer, max_pct, precision, ticks):
    W,H=1040,568
    lines=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">',
      '<title id="title">Guitar Toolkit v0.10.0 benchmark comparison</title>',
      '<desc id="desc">'+escape("September, v0.9.0, v0.10.0 respectively. "+". ".join(n+": "+", ".join(f"{x:.{precision}f}%" for x in values) for n,_,values in groups))+'</desc>',
      '<rect width="1040" height="568" rx="24" fill="#101824"/>',
      '<g font-family="system-ui, -apple-system, Segoe UI, sans-serif">']
    def text(x,y,s,size=17,color="#edf4ff",weight=400):
        lines.append(f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" fill="{color}">{escape(s)}</text>')
    text(45,48,"GUITAR TOOLKIT   /   v0.10.0 BETA",15,"#94b2d7",700)
    text(44,92,title,37,weight=730)
    text(46,125,subtitle,17,"#b7c6dc")
    colors=["#8292ab","#6ea7f5","#64e2bb"]
    for x,label,c in zip((46,200,330),("September","v0.9.0","v0.10.0"),colors):
        lines.append(f'<rect x="{x}" y="151" width="15" height="15" rx="4" fill="{c}"/>')
        text(x+23,164,label,16,weight=640)
    start,width=375,565
    for tick in ticks:
        x=start+tick*width/max_pct
        lines.append(f'<path d="M{x},207V498" stroke="#324055" stroke-width="1"/>')
        text(x-10,200,f"{tick:g}%",14,"#aebed5")
    for i,(name,desc,vals) in enumerate(groups):
        y=220+94*i
        text(46,y+30,name,19,weight=680)
        text(46,y+53,desc,14,"#aebed5")
        for k,(v,col) in enumerate(zip(vals,colors)):
            ya=y+k*25
            w=v*width/max_pct
            lines.append(f'<rect x="{start}" y="{ya}" width="{w:.2f}" height="17" rx="4" fill="{col}"/>')
            text(start+w+7,ya+14,f"{v:.{precision}f}%",15,"#f1f6ff",650 if k==2 else 500)
    lines.append('<path d="M45,519H995" stroke="#324055"/>')
    text(46,546,footer,15,"#aebed5")
    return "\n".join(lines+["</g></svg>",""])

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out-dir",type=Path,default=ROOT/"assets/benchmarks")
    a=p.parse_args()
    a.out_dir.mkdir(parents=True,exist_ok=True)
    charts=[
      ("v0.10.0-chords.svg",chord_data(),"Chord recognition improved",
       "Exact root and chord quality · higher is better",
       "Offline recording replay. Includes blanks and wrong names in the denominator.",100,1,(0,25,50,75,100)),
      ("v0.10.0-octaves.svg",octave_data(),"Fewer wrong-octave readings",
       "Octave errors per eligible frame · lower is better",
       "Offline replay. Acoustic and electric tests use separate references; see the changelog.",1.5,2,(0,0.5,1,1.5)),
    ]
    for filename,*args in charts:
        (a.out_dir/filename).write_text(figure(*args))
