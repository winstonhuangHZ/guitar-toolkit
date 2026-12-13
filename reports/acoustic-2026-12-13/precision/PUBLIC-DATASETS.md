# Public data: tuning precision versus tracking reliability

**How far off could the reading be?** In the steady, guitar-range portion of the resynthesised **bass** test, the v0.9.0 gauge's median absolute error was **0.78¢** and its 95th percentile was **2.60¢**. But 53 fresh readings missed by about an octave. In the worst such frame the gauge showed **+4.7¢** for the wrong note, an octave above the reference. A small number on the dial is not evidence that the right pitch was tracked.

This is a transfer test, **not** a six-string accuracy spec. The second corpus, real electric guitars, can establish whether the note was recognised and whether it wobbled, but cannot tell us exactly how many cents it was off. For known cent offsets see [controlled calibration](CALIBRATION.md); for actual acoustic microphone audio see [GuitarSet](../GUITARSET.md). No corpus establishes a universal maximum.

## MDB-stem-synth: time-varying reference F0

The [MedleyDB instrument metadata](https://github.com/marl/medleydb/tree/537bb7bad0601fc58e4fff8404f71658b86ef60e/medleydb/data/Metadata) for the 230 publisher stems has **no guitar-labelled stem**. We therefore used all 58 labelled `electric bass`, about 200 minutes, in Chromatic. No clip was selected by detector performance. The references are the publisher's resynthesis contours, not pitches inferred from MIDI.

- **All:** 149,692 voiced frame ends with F0 in the chromatic search range, 55–1,400 Hz. Of 239,846 tested frame ends, 59,297 were unvoiced, 30,854 voiced but outside range and three past the final annotation. Playback includes these frames; the error table does not.
- **Steady:** the last 104 reference points including the aligned label (299 ms) are in range and span at most 5¢. This excludes most attacks, changes, bends and releases. It is a test of steady tracking selected by *reference* stability, not detector stability.
- **Overlap:** steady with current reference between E2 and E6 at A440. This is an overlapping pitch range, not a claim that bass sounds like guitar or covers every fret. All cohorts overlap; do not add their counts.

Each row below uses **all fresh** readings in that cohort, including octave and gross errors. Errors are in cents; median, quantiles and maximum are absolute. “Oct” counts ±1 octave within 50¢.

| Revision / cohort / stage | Fresh / eligible | Bias | MAE | Median | RMSE | P90 | P95 | P99 | Max | Oct |
|:--|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|
| v0.9.0 / overlap / raw | 7,961 / 8,522 | +4.06 | 8.76 | 0.59 | 97.94 | 1.74 | 2.22 | 3.51 | 1,203.85 | 53 |
| v0.9.0 / overlap / stabilised | 7,961 / 8,522 | +4.00 | 9.01 | 0.78 | 98.00 | 2.15 | 2.59 | 3.62 | 1,203.60 | 53 |
| v0.9.0 / overlap / unrounded display | 7,961 / 8,522 | +4.00 | 9.01 | 0.78 | 98.00 | 2.15 | 2.59 | 3.62 | 1,203.60 | 53 |
| v0.9.0 / overlap / gauge | 7,961 / 8,522 | +4.00 | 9.01 | 0.78 | 98.00 | 2.14 | 2.60 | 3.61 | 1,203.55 | 53 |
| September / overlap / stabilised | 7,675 / 8,522 | +4.19 | 9.26 | 0.79 | 99.74 | 2.15 | 2.59 | 3.66 | 1,203.60 | 53 |
| v0.9.0 / steady / stabilised | 10,424 / 13,857 | +47.09 | 51.10 | 0.86 | 245.23 | 2.45 | 3.31 | 1,201.86 | 1,255.49 | 430 |
| September / steady / stabilised | 10,017 / 13,857 | +57.56 | 61.62 | 0.87 | 269.69 | 2.53 | 1,068.94 | 1,202.98 | 1,329.96 | 466 |
| v0.9.0 / all / stabilised | 115,700 / 149,692 | +71.52 | 120.57 | 10.72 | 339.27 | 260.82 | 1,068.36 | 1,259.15 | 5,473.22 | 4,131 |
| September / all / stabilised | 115,296 / 149,692 | +91.62 | 145.89 | 12.68 | 386.03 | 375.51 | 1,189.96 | 1,604.81 | 5,473.22 | 4,834 |

**Counting misses.** In the overlap, 7,961 readings were fresh, 165 held and 396 absent. Stabilised counts within **0.5 / 1 / 2 / 3 / 5¢** were **2,760 / 4,745 / 6,988 / 7,759 / 7,905** out of 8,522 opportunities. Requiring the right note *and* rounded gauge tolerance gives **2,764 / 4,750 / 6,982 / 7,750 / 7,897**. Thus the end-to-end ±5¢ gauge success rate was **92.7%**, not the 99% one might infer by ignoring unavailable readings. The maximum stabilised error *after* restricting to the 7,906 fresh estimates within half a semitone was 30.30¢; this conditional figure excludes the worst failures by construction.

**Where v0.9.0 helped.** In the overlap it retained all 7,675 September fresh frames and added 286. On the common frames 7,652 stabilised frequencies were identical; P95 was 2.595¢ in September and 2.593¢ now. This is mainly a coverage gain. Across the broader steady cohort the dramatic P95 change reflects the share of errors above 50¢ moving from 508/10,017 (5.07%) to 438/10,424 (4.20%), across the percentile boundary. The tail did not disappear. Of the 430 one-octave misses, 377 were below E2.

**Three failures to replay**, using IDs in [the manifest](mdb-sources.csv):

- Case 52, `TablaBreakbeatScience_Animoog_STEM_02`, 204.20 s: 138.68 Hz reference, 277.94 Hz stabilised. The wrong octave looks close to tuned. This is the overlap maximum.
- Case 18, `HezekiahJones_BorrowedHeart_STEM_04`, 224.65 s: 58.38 Hz reference against 120.56 Hz stabilised. The +1,255.49¢ steady maximum is just outside the ±50¢ octave bucket.
- Case 31, `MusicDelta_Disco_STEM_02`, 52.10 s: 57.76 Hz against 1,363.48 Hz during a rapidly changing passage. Both builds failed. The +5,473.22¢ maximum reflects a gross tracking failure in a transition, not a constant calibration offset.

**Acquisition and jitter.** MDB has no pluck labels. As a proxy we took voiced entries after at least 35 consecutive unvoiced labels (≈102 ms), followed by at least 105 consecutive in-range labels (≈302 ms). Starting at that entry we required two successive fresh ±5¢ frames in the first 300 ms; timing is to the second frame, and display/gauge also require note identity. Only 384/1,340 stabilised entries acquired (median / P90 among successes 204 / 283 ms) versus 372/1,340 in September. These may be moving notes; this is **not** hardware latency. Overlap stabilised jitter was 1.13 / 1.71¢ (P50 / P90 across 539 contiguous runs of ≥4 fresh frames within 50¢; sample SD of signed residuals). Gauge jitter additionally requires the right note. Dropouts break a run.

## IDMT-SMT-Guitar: real electric guitar, no cent ground truth

We followed the V2 archive folders and enclosed dataset description (§2.1), not the order of the Zenodo prose. The 312 isolated single-note files in `dataset1` cover four pickup settings across Fender Stratocaster and Ibanez RG2820, six strings, frets 0–12. The archive's acoustic Crafter GAE-8/N belongs to dataset 4, annotated for patterns/chords rather than individual calibrated F0. No cent-accuracy numbers are inferred from those labels or from the nominal MIDI in dataset 1.

| Stabilised playback | Eligible | Fresh | Correct nominal MIDI | One octave off | Held |
|:--|--:|--:|--:|--:|--:|
| Both revisions, Chromatic attack | 1,560 | 1,537 | 1,523 | 0 | 1 |
| Both revisions, Chromatic steady | 3,943 | 3,943 | 3,928 | 15 | 0 |
| v0.9.0, Chromatic decay | 7,246 | 7,154 | 7,059 | 95 | 92 |
| September, Chromatic decay | 7,246 | 6,920 | 6,828 | 92 | 326 |
| Both revisions, Standard steady, 24 open strings | 304 | 304 | 304 | 0 | 0 |

- All 312 Chromatic clips acquired two consecutive fresh nominal matches, 100 / 110 ms median / P90 to the second match relative to XML onset. Both builds' steady within-clip pitch SD had median / P90 of 0.76 / 1.64¢ (Standard open subset 0.66 / 1.33¢). This includes real string drift. **A steady reading can still be wrong.**
- Four clips account for all 15 steady octave errors. Two Ibanez recordings of D3 on the A string, fret 5 (`G53-50205-*`), account for 11. In decay, v0.9.0 yielded 231 more correct frames but also three more octave errors. The open-string sample is small and overlaps the 312 clips.
- XML event interval is (onset, offset]. Attack is the first 250 ms, steady is 450–1,050 ms inclusive and decay is later. The intervening settling frames remain in the raw output and acquisition calculation. Raw and stable match by nearest MIDI; display and gauge by selected target. Jitter uses at least four fresh steady matches per clip, not an F0 reference. **Bias, MAE, RMSE, cent error quantiles, maxima and threshold accuracy are not identifiable here.**

## Protocol, evidence and reproduction

[Replay code](../../../Scripts/benchmarks/precision/public_tuner.py) uses the [calibration harness](CALIBRATION.md) with v0.9.0 (`9a1c23bdf94ab4940780dded6a8f77a468053c66`) and September (`255e1a26846f16a5e9cfaf150d92c0ed575e432e`). Mono 44.1 kHz 16-bit PCM is divided by 32,768, not peak-normalised. Each file and preset starts fresh; tracking state persists through each entire stem. This is the microphone analysis profile **before** Apple EQ, not a physical input capture or rendered UI test. The 50 ms frame clock is simulated. Adjacent frames share audio, and longer passages contribute more frames.

MDB pairs each frame end with the nearest zero-centred 128/44,100 s reference tick (≤1.46 ms), without tuning a lag. Errors use 1,200 log₂(estimate/F0) or, for display/gauge, reported cents less 1,200 log₂(F0/target Hz). The gauge uses the main view's one-decimal formatting. A held stabilised value is not fresh. Raw observations are scored whenever present. The nearest reference MIDI uses A440. Ordinary threshold counts are numerical; the separate identity-constrained counts require agreement with the reference note. Octave buckets in the JSON cover ±1…4 octaves with a 50¢ tolerance. Nothing is octave-folded out of the primary statistics.

- [MDB metrics](mdb.json): keyed by revision/cohort/stage, including signed median, all threshold counts, target identity, conditional statistics (`close_stats`: fresh errors ≤50¢), worst frame and acquisition or jitter. [Source IDs and hashes](mdb-sources.csv) map to [paired frame outputs](mdb-frames-01.csv.gz), shards `mdb-frames-01.csv.gz` through `09`. Each row has both releases; `old_*` is September, `=` repeats the current field and an empty field means unavailable. Reference contours are not reproduced.
- [IDMT metrics](idmt.json), [source IDs and hashes](idmt-sources.csv), [per-clip steady results](idmt-stable.csv) and [frame outputs](idmt-frames.csv.gz). The original run read selected ZIP members via byte ranges and verified their ZIP CRCs; the manifest adds SHA-256 for each WAV/XML pair. No whole-ZIP verification is claimed. The full MDB tarball was verified against the publisher MD5.

Use the two executables built as in [calibration](CALIBRATION.md#reproduce), Python 3.12 and NumPy 2.3.5. Obtain the two publisher archives separately. From the report checkout root:

```sh
git clone https://github.com/marl/medleydb.git /tmp/medleydb
git -C /tmp/medleydb checkout 537bb7bad0601fc58e4fff8404f71658b86ef60e
script=Scripts/benchmarks/precision/public_tuner.py
python3 "$script" idmt /path/to/IDMT-SMT-GUITAR_V2.zip /tmp/gt90 /tmp/gtsep /tmp/public-results
python3 "$script" mdb /path/to/MDB-stem-synth.tar.gz /tmp/gt90 /tmp/gtsep /tmp/public-results \
  --metadata /tmp/medleydb/medleydb/data/Metadata
```

[**MDB-stem-synth v1.0.0**](https://doi.org/10.5281/zenodo.1481172), [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/): J. Salamon, R. Bittner, J. Bonada, J. J. Bosch, E. Gómez and J. P. Bello, *An analysis/synthesis framework for automatic f0 annotation of multitrack datasets*, ISMIR 2017. Original metadata: R. M. Bittner et al., *MedleyDB: A Multitrack Dataset for Annotation-Intensive MIR Research*, ISMIR 2014.

[**IDMT-SMT-Guitar V2**](https://doi.org/10.5281/zenodo.7544110), [CC BY-NC-ND 4.0](https://creativecommons.org/licenses/by-nc-nd/4.0/): Christian Kehling, Andreas Männchen and Arndt Eppler, Fraunhofer IDMT. This noncommercial evaluation distributes detector measurements and scripts only, not the source recordings or annotation files. Upstream licences remain separate from the app's MIT licence.
