# Tuner precision and chord recognition benchmark

**Tested build:** [v0.9.0](https://github.com/winstonhuangHZ/guitar_tuner/releases/tag/v0.9.0), commit [`9a1c23b`](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66). **Baseline:** September 25, 2026 development snapshot [`255e1a2`](https://github.com/winstonhuangHZ/guitar_tuner/commit/255e1a26846f16a5e9cfaf150d92c0ed575e432e). The baseline is identified by commit, not a release version. The paired comparison covers the tuner only.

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
