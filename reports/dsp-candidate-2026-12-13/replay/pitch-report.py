"""Short candidate-versus-v0.9.0 summary; no fitting."""
import json,sys
from pathlib import Path
original = Path("frozen/reports/acoustic-2026-12-13")
ref = original/"precision"
def load(folder,file):
    return json.loads((folder/file).read_text())
def render(x,fields):
    return " ".join(str(round(x[k],3)) if isinstance(x.get(k),float) else str(x.get(k)) for k in fields.split())
def show(c):
    folder=Path(c)
    tag=folder.name
    print(tag)
    if (folder/"pitch-guard.json").exists():
        q=load(folder,"pitch-guard.json")
        b=load(original,"guitarset.json")
        fields="frames fresh held within_5 within_10 within_50 median_abs p90_abs octave_pm50 notes_with_hit50"
        print(fields)
        for k,r in [("v0.9.0",b["pitch"]),("overall",q["overall"]),("val",q["validation"])]:
            print(k,render(r,fields))
        print("delta by string", {k:[r[n]-b["pitch_by_string"][k][n] for n in ("within_5","within_50","octave_pm50")] for k,r in q["strings"].items()})
    if (folder/"calibration-summary.json").exists():
        b=load(ref,"calibration-summary.json")["v0.9.0"]
        q=load(folder,"calibration-summary.json")[tag]
        print("calibration identical", b==q)
        for k in q:
            if q[k]!=b[k]:
                def get(d):
                    r=d["conditions"]["steady"]["gauge"]
                    return [r["fresh"],r["within"]["5"],round(r["mae"],3),round(r["p90_p95_p99_abs"][1],3),round(r["max_abs"],3),d["tracking"]["gauge"]["acquired"]]
                print(k,get(b[k]),get(q[k]))
    if (folder/"idmt.json").exists():
        q,b=load(folder,"idmt.json"),load(ref,"idmt.json")
        for k,r in sorted(q.items()):
            if k.endswith("/stable"):
                orig=b[k.replace(tag,"v0.9.0")]
                if orig!=r:
                    fs="eligible fresh matched octave"
                    print(k, render(orig,fs),render(r,fs),str(r.get("jitter_cents_p50_p90","")))
    if (folder/"mdb.json").exists():
        q=load(folder,"mdb.json")
        for k,r in sorted(q.items()):
            if k.endswith("/stable") and k.startswith(tag):
                orig=q[k.replace(tag,"v0.9.0")]
                fs="fresh median_abs p95 p99 maximum octave"
                print(k,render(orig,fs),orig["within"]["5"],render(r,fs),r["within"]["5"])
for c in sys.argv[1:]: show(c)
