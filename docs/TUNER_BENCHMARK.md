# Tuner precision and chord recognition benchmark

**Tested build:** [v0.9.0](https://github.com/winstonhuangHZ/guitar_tuner/releases/tag/v0.9.0), commit [`9a1c23b`](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66). **Baseline:** September 25, 2026 development snapshot [`255e1a2`](https://github.com/winstonhuangHZ/guitar_tuner/commit/255e1a26846f16a5e9cfaf150d92c0ed575e432e). The baseline is identified by commit, not a release version. The paired comparison covers the tuner only.

## v0.10.1 acoustic octave tracking

![Two acoustic benchmarks: reserved GuitarSet near-octave errors and wrong held octaves in a controlled decay test.](../assets/benchmarks/v0.10.1-acoustic.svg)

| Offline comparison | Reference | Intermediate | Revised |
| --- | ---: | ---: | ---: |
| GuitarSet 04–05 near-octave frames, 10,096 eligible | 126 (v0.10.0) | 104 (integration) | **81** (Revised Multi-source, before hold fix) |
| Wrong held octave frames within 200 ms of a correct reading, 108 generated decay clips | 44 (Revised Multi-source, before hold fix) | — | **0** (v0.10.1 held-output fix) |

- **Recorded acoustic guitar:** The octave criterion is within 50¢ of either one-octave error on a fresh reading. GuitarSet players 04–05 are from the same dataset and have appeared in earlier reports; they are not a fresh external holdout. The 81 count comes from the frozen experiment `94a5041`, not a rerun of every GuitarSet clip on the packaged build. The comparator revisions are v0.10.0 `83f2309` and integration candidate `e01d087`. [Paired counts, stage ledger and exact hashes](https://github.com/winstonhuangHZ/guitar_tuner/tree/b107677be46633a4a04bea6797d2367ecf2248fb/reports/acoustic-six-way).
- **Held-output fix:** The 44 affected readings came from 12 of 36 upper-note clips. The fix `5540c3a` eliminated those holds and kept all 266 fresh corrections. In a separate 108-clip paired check it corrected 93 held frames without any newly wrong holds, changing no fresh/blank rows. The 240-case switch suite and recorded acoustic-pluck outputs were unchanged. [Raw replays and checks](../reports/acoustic-revised-hold/HOLD-FIX.md).
- **What remains:** The fresh weak-fundamental stress case still produces false octave readings; the independent percussion sample also produced pitch reports on unpitched hits. None of the plotted results tests the app's live microphone path. [Finalist comparison](https://github.com/winstonhuangHZ/guitar_tuner/tree/f45bc80befaff75d2844dc8f85b161b2bfe7f4e7/reports/acoustic-finalists).

## v0.10.0 release comparison

v0.10.0 uses the DSP from the refined candidate (`86d0b33b3e0a5ee5cf34a5907716a95d14114d01`). September and v0.9.0 refer to the exact revisions above. This section is separate from the original v0.9.0 report below.

![Three-version chord recognition comparison](../assets/benchmarks/v0.10.0-chords.svg)

![Three-version octave error comparison](../assets/benchmarks/v0.10.0-octaves.svg)

| Metric | September `255e1a2` | v0.9.0 `9a1c23b` | v0.10.0 DSP |
| --- | ---: | ---: | ---: |
| GuitarSet accompaniment: exact chord | 7,363/36,577 (20.1%) | 5,748/36,577 (15.7%) | **14,898/36,577 (40.7%)** |
| GuitarSet complete triad: exact chord | 3,919/10,918 (35.9%) | 3,327/10,918 (30.5%) | **8,189/10,918 (75.0%)** |
| GADA isolated acoustic chords: exact chord | 57/79 | 55/79 | **76/79** |
| IDMT isolated electric chords: exact chord | 541/880 (61.5%) | 531/880 (60.3%) | **872/880 (99.1%)** |
| GuitarSet sustained acoustic notes: octave errors | 270/27,108 | 295/27,108 | **270/27,108** |
| GuitarSet sustained acoustic notes: fresh within 5¢ | 11,909/27,108 (43.9%) | 12,552/27,108 (46.3%) | **12,852/27,108 (47.4%)** |
| IDMT steady electric notes: octave errors | 15/3,943 | 15/3,943 | **0/3,943** |
| IDMT decaying electric notes: octave errors | 92/7,246 | 95/7,246 | **10/7,246** |

The chord chart compares the name each version would show on the same recordings. September did not have the later confidence tiers. The exact denominator includes wrong names and abstentions. Complete GuitarSet triads require all three annotated pitch classes at the window centre; IDMT chords are isolated electric strums, not continuous accompaniment. The tuned candidate reports less often than the first experimental checkpoint, trading some correct names for fewer wrong ones. See [the refinement comparison](../reports/dsp-candidate-2026-12-13/refinement/README.md) for the latency and blank-label trade-offs.

The octave chart counts GuitarSet fresh stabilised estimates within 50¢ of a ±1-octave error, measured against each annotated acoustic pitch contour. IDMT counts an octave difference from the nominal MIDI note in annotated electric single-note windows. Its labels do not support absolute cent accuracy. Chart percentages divide by all eligible frames, not only by frames that received an estimate. v0.10.0 matches September's acoustic octave count; it does not beat it. These are offline pre-EQ replays, not measurements from a Mac or iPhone microphone.

[Final GuitarSet tuner rerun](../reports/dsp-candidate-2026-12-13/release-v0.10.0-pitch.json) · [final IDMT tuner rerun](../reports/dsp-candidate-2026-12-13/release-v0.10.0-idmt.json) · [SHA and results ledger](../reports/dsp-candidate-2026-12-13/LEDGER.md). Regenerate both charts with `python3 Scripts/benchmarks/plot-release-010.py`.

## Real recordings

| Dataset and scope | v0.9.0 | September `255e1a2` |
| --- | --- | --- |
| [GuitarSet](https://doi.org/10.5281/zenodo.3371780), sustained single-note frames from 180 acoustic solo excerpts | 23,772/27,108 (**87.7%**) fresh within ±50¢; 12,552/27,108 (**46.3%**) within ±5¢. Median absolute difference **5.35¢** among fresh readings. | Not replayed for this comparison |
| [GuitarSet](https://doi.org/10.5281/zenodo.3371780), 177 acoustic accompaniment excerpts | **15.7%** exact chord root and quality across 36,577 eligible frames; **30.5%** on 10,918 frames whose entire annotated major or minor triad was active at the centre of the analysis window. | Not tested |
| [GADA](https://gingerpianist.github.io/GADA_demo_page/), 8 isolated strums on two acoustic guitar models | **55/79 (69.6%)** exact chord frames, majority-correct on **6/8** clips. | Not tested |
| [IDMT-SMT-Guitar](https://doi.org/10.5281/zenodo.7544110), 312 isolated electric-guitar clips | **3,928/3,943** steady nominal note matches, with **15** octave errors. In decay, **7,154/7,246** frames had a fresh reading. | Same steady note and octave counts; **6,920/7,246** fresh decay frames. |

GuitarSet compares with time-varying pitch contours. IDMT supplies nominal note labels, not calibrated frequencies; its counts measure note identity and coverage, not cent-level accuracy. Exact chord results include missed detections in the denominator and apply to the specified reference labels. The eight GADA clips are a demonstration subset, not representative of acoustic guitars generally.

## Known-frequency and resynthesised tests

| Test | v0.9.0 | September `255e1a2` |
| --- | --- | --- |
| Clean generated plucks, settled | All 2,184 frames within **0.05¢** at raw detector precision (max **0.048¢**); stabilised max **0.028¢**; rounded gauge max **0.05¢** | Same results to the precision shown |
| Generated plucks with 15 dB nominal steady SNR | Rounded gauge **P95 1.55¢**, steady max **3.45¢**, decay max **11.75¢** | Same results to the precision shown |
| Quiet generated plucks (−45 dBFS peak), steady gauge | **1,089/1,092 (99.7%)** fresh | **180/1,092 (16.5%)** fresh |
| [MDB-stem-synth](https://doi.org/10.5281/zenodo.1481172), steady resynthesised bass in the E2–E6 guitar range | Stabilised **P95 2.59¢**, **7,961/8,522** fresh, **53** octave errors; rounded gauge P95 **2.60¢** | Stabilised **P95 2.59¢**, **7,675/8,522** fresh, **53** octave errors |

MDB did not contain six-string guitar stems. Its resynthesised bass test provides annotated F0 and exposed large octave outliers even in steady passages. Strong partial stretch also produced systematic errors in generated tests. Clean digital results are not a universal accuracy bound.

All results are **offline replays** before Apple input EQ, not tests of a live macOS or iOS microphone, input hardware, or GUI timing. “Fresh” excludes held readings. The **[full acoustic report, raw tables and replay scripts](https://github.com/winstonhuangHZ/guitar_tuner/tree/a5194f42458f9794e46d9fe2f4c2b356710102d6/reports/acoustic-2026-12-13)** and **[precision methods and per-frame results](https://github.com/winstonhuangHZ/guitar_tuner/tree/a5194f42458f9794e46d9fe2f4c2b356710102d6/reports/acoustic-2026-12-13/precision)** are pinned to the benchmark snapshot.
