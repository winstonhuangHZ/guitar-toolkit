"""Paired, player-stratified GuitarSet track bootstrap. Never resample individual frames."""
from pathlib import Path
import json
import sys

import numpy as np


def compare(a, b, names):
    rng = np.random.default_rng(20261213)
    def blocks():
        for pid in sorted({n[:2] for n in names}):
            ix = np.array([i for i,n in enumerate(names) if n.startswith(pid)])
            yield rng.choice(ix, size=(5000, len(ix)), replace=True)
    draws = np.concatenate(list(blocks()),axis=1)
    results = {}
    for group, numerator, denominator in [
        ("all","exact","frames"), ("all","reported","frames"),
        ("all","root","frames"), ("all","exact","reported"),
        ("all","same_root_power_error","frames"), ("complete","exact","frames"),
        ("power","exact","frames"), ("transitions","wrong_power_any_root","non_power"),
        ("transitions","label_switch","adjacent_named"),
        ("transitions","blank_switch","adjacent"),
        ("transitions","isolated_wrong_name","adjacent_named_triples"),
        ("transitions","first_hit_by_200ms","transitions"),
        ("transitions","locked_by_700ms","transitions"),
        ("transitions","old_label_after_250ms","transitions")
    ]:
        pairs = np.array([[t[n][group].get(k,0) for t in (a,b) for k in (numerator,denominator)]
                          for n in names], dtype=np.float64)
        # Positive means candidate's rate rose (not necessarily a desirable change).
        def delta(x):
            return 100*(x[...,2]/x[...,3]-x[...,0]/x[...,1])
        totals = pairs.sum(axis=0)
        if totals[1] == 0 or totals[3] == 0:
            continue
        valid = pairs[(pairs[:,1]>0) & (pairs[:,3]>0)]
        diff = delta(valid)
        sums = pairs[draws].sum(axis=1)
        boot = delta(sums[(sums[:,1]>0) & (sums[:,3]>0)])
        results["/".join([group,numerator,denominator])] = dict(
            counts=totals.astype(int).tolist(), delta_pp=float(delta(totals)),
            percentile95_pp=np.percentile(boot,[2.5,97.5]).tolist(), valid_draws=len(boot),
            tracks_increased=int((diff>0).sum()), tracks_decreased=int((diff<0).sum()),
            tracks_tied=int((diff==0).sum()))
    return results


if __name__ == "__main__":
    source, candidate = map(Path, sys.argv[1:])
    a,b = [json.loads((path/"tracks.json").read_text()) for path in (source,candidate)]
    assert set(a)==set(b) and len(a)==177
    for name in a:
        for key in ("all","complete","power"):
            assert a[name][key]["frames"] == b[name][key]["frames"]
    lanes = {"pooled": sorted(a), "dev_00_03": sorted(n for n in a if n[:2] < "04"),
             "validation_04_05": sorted(n for n in a if n[:2] >= "04")}
    scores = {key: compare(a,b,names) for key,names in lanes.items()}
    (candidate/"paired.json").write_text(json.dumps(scores,indent=2,sort_keys=True,allow_nan=False)+"\n")
    for key in lanes:
        print(key, len(lanes[key]), scores[key]["all/exact/frames"], scores[key]["complete/exact/frames"])
