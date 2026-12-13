# Replaying the acoustic octave audit

Use a checkout containing the two tested Git objects. The release reference is `83f2309af701725fc952d01a6c5bc7921a466c8c`. The evaluation used its identical analysis sources from `86d0b33b3e0a5ee5cf34a5907716a95d14114d01`. This is offline mono analysis **before** hardware, input EQ and UI. No scores are latency or accuracy claims for a live Mac or iPhone.

## Inputs and commands

From a fresh data folder, place the following files together. Do not redistribute them with the report.

- [GuitarSet 1.1.0](https://zenodo.org/records/3371780): original `annotation.zip` and `audio_mono-mic.zip`.
- [Guitar Fretboard Notes, snapshot a33a262](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes/tree/a33a26243e88e7ccd4893bee30eac3219ec8bef8/data): save `test-00000-of-00001.parquet` and `train-00000-of-00001.parquet` as `fretboard-test.parquet` and `fretboard-train.parquet`. All acoustic rows are used; the publisher split here is **not** a held-out test.

Checksums are enforced by `replay_io.py` and the existing acoustic scorer. Tested: Linux x86-64, Swift 6.0.3, Python 3.12.16, NumPy 2.3.5, PyArrow 26.0.1 and FFmpeg 7.1.6. Keep Python assertions enabled. Set R to the repository, D to this script directory, and C to the **tested DSP commit**, not a floating branch:

```bash
bash "$D/run.sh" "$R" 83f2309af701725fc952d01a6c5bc7921a466c8c release
bash "$D/run.sh" "$R" "$C" candidate release
```

Use new output directories. The first command produces `release/ledger.csv`; the second produces `candidate/paired.json` and `candidate/paired.csv`. Compare each run's `joined.csv` for all controlled switches. The build helper's `v0.9.0` argument means **modern tracker API**, not the source revision. The runner exports the exact Git revision into a disposable directory. It uses the project's PrecisionReplay and acoustic scorer; the trace-only copy is for the baseline, never the candidate. Linux and Apple vector implementations can differ at thresholds. Intermediate frame dumps, source copies and binaries do not belong in the report.

## Interpreting the ledger

- Time is the right edge of the analysis window (seconds, 50 ms cadence, 44.1 kHz). Strings are numbered 6 low to 1 high. The note index is zero-based on that string. An event is **clip + string + note index**, not a run of contiguous wrong frames. The primary reference is the nearest valid contour frequency, not rounded MIDI or the pitch displayed to the user. Every eligible tuple is checked against the original scorer.
- The ledger retains all 270 baseline fresh stabilised errors at 1,150–1,250 absolute cents inclusive, including disputed reference cases. Errors are signed `1200 log2(estimate/reference)`. Three raw errors are just outside the band before median filtering. Held and blank rows never count as fixes. A change to another large error is not a correction either.
- `make_trace.py` exposes the selected, first-qualifying and tallest lag in a **temporary copy**. `run_trace.py` checks all 12 ordinary output columns for the 49,261 frames in the 77 affected clips before accepting a trace. An alternative reference peak is an admitted local-peak lag within ±50 cents using the **integer** lag frequency. It is not an alternate end-to-end estimate. “Below 85%” is relative to the tallest admitted peak. “No reference lag” does not imply no spectral energy.
- The independent microphone screen uses the matching 4,096-sample window, removes DC, applies a Hann window and zero-pads to a 65,536-point FFT. The lower candidate is the contour frequency for upward errors, half that for downward ones. Inspect its first 12 harmonic positions below 4 kHz. A local peak must be within max(1 unpadded bin, 2% of harmonic frequency), capped at 22% of the lower candidate spacing; no more than 24 dB below the strongest 45–4,000 Hz local peak; and at least twice the amplitude at both adjacent half-order positions. Two or more accepted odd orders mark support for a lower harmonic grid. This is **not identification of the string or proof of the played octave**. Another ringing string can supply such peaks; sparse odd evidence is ambiguous. Neither this screen nor pickup evidence changes the score.
- `paired.csv` lists the original 270 plus every other eligible row whose raw frequency, stabilised frequency or hold status changed, including all newly introduced octave errors. Align by clip and timestamp. `paired.json` contains raw and stabilised flows and disjoint status bins: within 5 cents, within 50 excluding 5, near octave, other miss, held, blank. Coverage and hit rates use **all eligible** frames; error percentiles use only available values. `original_events` considers the original error rows only; an affected event can have a new error at a different timestamp. Events and frames are correlated.

## Transition and isolated-note controls

- For real transitions, take consecutive onset-sorted note annotations with prior offset to new onset gap −50 to +250 ms. Both notes need at least one eligible contour frame; the successor must have one within 250 ms. Round the interval between the last prior and first next eligible contours to a semitone. “All” counts jumps of at least five semitones (292); five round to a full octave. Smaller intervals are tabulated separately. Prompt means any fresh ±50-cent hit within 250 ms; lock requires two consecutive fresh hits 50 ms apart, measured at the second. This checks the target note, not a requirement that the detector had already acquired the preceding note.
- Fretboard Notes uses all 234 acoustic samples chromatically and the 18 opens again in Standard. Original windows relative to the first 10 ms block ≥10% peak RMS: [150,750) and [750,1500) ms. Legacy nominal-hit totals include holds; fresh-only totals are explicit. Original nominal bins are −50 to <50 cents, and 1,150 to <1,250 absolute cents for the octave. Do not use these nominal labels for precise cent error.
- The 36 **constructed** switches use those open and 12th-fret recordings both ways for each source/string. Each excerpt lasts 1 s including ≈15 ms before the onset block (zero-padded if needed); 221-sample cosine edge tapers, no normalisation or overlap. A continuous tracker crosses the splice. Hit and lock times are relative to the splice, not a physical pluck; lock is the second of two consecutive fresh target-bin hits. Stale counts only fresh prior-bin hits, with held counted separately, at 150–750 ms inclusive. `previous_acquired` means at least one fresh source-bin hit in the last five pre-splice frames; all joins remain scored. These are not performed octave changes.

To group results by the release's independent acoustic evidence, use the companion reference audit's 270-row table. Set REFCSV to its `reference.csv` file, then run:

```bash
python3 "$D/by_evidence.py" release/ledger.csv "$REFCSV" candidate/paired.csv candidate/evidence.json
```

This generates `evidence.json`, a compressed copy of the full changed-frame matrix, and `octave-outcomes.csv`. Numeric IDs are the original 270; “new” marks an introduced octave miss that was **not** in the baseline census. The direction column refers to the original octave error, or to the new error if it is newly introduced. The mechanism labels apply only to the release.

For each new octave error, the following writes its neighbouring eligible reference values (±250 ms) and the eight largest local peaks in each of two microphone windows (4,096 and 6,615 samples). Frequencies are in Hz; levels are in dB relative to the strongest in-band local maximum in the same 45–4,000 Hz window. These peaks are descriptive, without a prominence cut. No row or score changes.

```bash
PYTHONPATH="$R/Scripts/benchmarks/acoustic" python3 "$D/introduced.py" candidate candidate/introduced.json
```
