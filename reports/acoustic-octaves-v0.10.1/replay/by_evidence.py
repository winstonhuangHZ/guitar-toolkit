"""Link the baseline-only diagnoses to AFTER statuses; new errors are counted separately."""
from collections import Counter,defaultdict
import csv,json,sys
from pathlib import Path
ledger,reference,paired,output=map(Path,sys.argv[1:])
def load(path):
    with path.open() as f:
        rows=list(csv.DictReader(f))
        mapping={(r["clip"],float(r["time"])):r for r in rows}
        assert len(mapping)==len(rows)
        return mapping
base,ref,changes=map(load,(ledger,reference,paired))
assert len(base)==270 and set(base)==set(ref) and set(base)=={k for k,r in changes.items() if r["old_direction"]}
summary=defaultdict(lambda:defaultdict(Counter))
for k,r in base.items():
    other=ref[k]
    pair=changes[k]
    assert r['event']==other['event']==pair['event']
    for group,label in [('reference',other["evidence"]),('path',r['decision']+'_'+r['reference_peak_status']),
                        ('player',r["player"]),('spectrum',r["direction"]+'_'+r["mic_status"]),
                        ('strings','string_'+r["string"]),('eligibility','all')]:
        c=summary[group][label]
        c["total"]+=1
        c[pair["after"]]+=1
        c["correct_50"]+=pair["after"] in ("within5","within50_other")
        c["raw_hz_changed"]+=pair["old_raw_hz"]!=pair["new_raw_hz"]
summary["introduced"]=Counter(r["new_direction"] for r in changes.values() if r["new_direction"] and not r["old_direction"])
output.write_text(json.dumps(summary,indent=2,sort_keys=True)+'\n')
print(summary['reference'],summary['eligibility'],summary["introduced"])

# Compact review table for the original 270 and every newly introduced octave row.
# Full list of changed rows remains in paired.csv (or its gzip copy).
import gzip
with open(output.with_name("octave-outcomes.csv"),"w",newline="") as f:
    keys=["id","clip","time","event","direction","decision","evidence","before","after",
          "old_error_cents","new_error_cents","old_stable_hz","new_stable_hz"]
    writer=csv.DictWriter(f,fieldnames=keys,lineterminator="\n")
    writer.writeheader()
    for k,pair in changes.items():
        if k not in base and not pair["new_direction"]:continue
        row={name:pair[name] for name in keys if name in pair}
        row.update(id=base[k]["id"] if k in base else "new",direction=pair["old_direction"] or pair["new_direction"],
                   decision=base[k]["decision"] if k in base else "not_release_error",
                   evidence=ref[k]["evidence"] if k in base else "not_release_error")
        writer.writerow(row)
output.with_name("paired.csv.gz").write_bytes(gzip.compress(paired.read_bytes(),mtime=0))
