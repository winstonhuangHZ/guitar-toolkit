#!/usr/bin/env python3
"""Repack raw calibration CSV by release and condition for reviewable downloads."""
import argparse
import csv
import gzip
import io
from contextlib import ExitStack
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("root", type=Path, help="Output directory from calibration.py")
a = p.parse_args()
r = a.root
with (r/"calibration-manifest.csv").open(newline="") as source:
    cases = {v["case"]:v["scenario"] for v in csv.DictReader(source)}
out = r/"calibration-raw"
out.mkdir(exist_ok=True)
with gzip.open(r/"calibration-frames.csv.gz","rt",newline="") as data, ExitStack() as stack:
    rows=csv.DictReader(data)
    writers={}
    for row in rows:
        release, condition = row["release"],cases[row["case"]]
        key=(release,condition)
        if key not in writers:
            dataset=stack.enter_context(io.TextIOWrapper(
                gzip.GzipFile(filename=out/f"{release}-{condition}.csv.gz",mode="wb",mtime=0),
                newline=""))
            writers[key]=csv.DictWriter(dataset,fieldnames=rows.fieldnames)
            writers[key].writeheader()
        writers[key].writerow(row)
assert len(writers)==14
