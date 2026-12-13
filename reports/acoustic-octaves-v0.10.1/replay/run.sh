#!/bin/bash
# Usage from the four-input directory: bash /path/to/run.sh <repo> <revision> <new-folder> [prior-folder]
# No fourth argument builds the release census; otherwise compares against the prior folder.
set -eu -o pipefail
D=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$1" && pwd)
SHA=$(git -C "$R" rev-parse --verify "$2^{commit}")
B="$R/Scripts/benchmarks"
export PYTHONPATH="$B/acoustic${PYTHONPATH:+:$PYTHONPATH}"
O="$3"
mkdir "$O"
mkdir "$O/src"
echo "$SHA" > "$O/revision.txt"
git -C "$R" archive "$SHA" Sources/GuitarTunerKit | tar -x -f - -C "$O/src"
bash "$B/precision/build-precision.sh" "$O/src" "$O/dsp" v0.9.0
python3 "$D/replay_io.py" "$O/dsp" "$O" "${JOBS:-4}"
python3 "$D/isolated.py" "$O/dsp" fretboard-test.parquet fretboard-train.parquet "$O/fretboard.csv.gz"
python3 "$D/joins.py" "$O/dsp" fretboard-test.parquet fretboard-train.parquet "$O/joined.csv"
if [ "$#" -eq 3 ]; then
    python3 "$D/eligible.py" "$O" "$O"
    python3 "$D/make_trace.py" "$O/src" "$B/precision" "$O/private-build"
    bash "$O/private-build/build-precision.sh" "$O/private-build" "$O/trace" v0.9.0
    python3 "$D/run_trace.py" "$O" "$O/trace" "$O/census.csv" "$O/trace.csv"
    python3 "$D/audit.py" "$O/census.csv" "$O/trace.csv" "$O/ledger.csv"
else
    python3 "$D/compare_pitch.py" "$4" "$O" "$O"
fi
