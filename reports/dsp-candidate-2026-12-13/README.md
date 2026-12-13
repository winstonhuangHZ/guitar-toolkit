# DSP candidate: chord recognition and tuner accuracy

**Development candidate, not a release.** Compared with v0.9.0 (`9a1c23bdf94ab4940780dded6a8f77a468053c66`) and the 25 September baseline (`255e1a26846f16a5e9cfaf150d92c0ed575e432e`). Integrated DSP under test: `67e5764d7eafa2345a2bcfb7bb4411fffed629d7`. This report covers headless replay, before Apple input EQ; it is not an app or live microphone test.

**Follow-up:** [Precision-first chord refinement and rare-jump guard](refinement/README.md). The tables below retain the original checkpoint measurements.

## Real recordings: chords

GuitarSet players 00–03 were available for development; 04/05 were reserved until the integrated candidate was frozen. IDMT chords and single-note negatives were never used for tuning. The same frozen scorer and denominators were used on both builds.

| Test | v0.9.0 | Candidate raw | Candidate live-card ranking |
| --- | ---: | ---: | ---: |
| GuitarSet all mapped accompaniment | 5,748/36,577 (15.7%) | 14,786/36,577 (40.4%) | **15,210/36,577 (41.6%)** |
| GuitarSet complete active major/minor triads | 3,327/10,918 (30.5%) | 8,060/10,918 (73.8%) | **8,283/10,918 (75.9%)** |
| Held-out players 04/05, mapped accompaniment | 1,661/10,628 (15.6%) | 4,603/10,628 (43.3%) | **4,750/10,628 (44.7%)** |
| Held-out players 04/05, complete triads | 830/3,092 (26.8%) | 2,404/3,092 (77.7%) | **2,476/3,092 (80.1%)** |
| GADA isolated acoustic strums | 55/79 (69.6%); 6/8 majority-correct | 76/79 (96.2%); 8/8 | 76/79 (96.2%); 8/8 |
| IDMT 88 isolated electric chord strums | 531/880 (60.3%); 47/88 majority-correct | 870/880 (98.9%); 87/88 | 872/880 (99.1%); 88/88 |

The candidate reports more names: **28,537 vs 15,342** accompaniment frames. More correct names is not the same as fewer wrong names: **13,327 vs 9,594** named frames were still wrong. In contrast, on held-out IDMT single-note negatives, false chord names dropped **67 → 2 out of 3,120** frames on the live-card replay. Wrong same-root power chord labels fell **4,306 → 2,958** in pooled GuitarSet. The improvement was not confined to the training players: the paired whole-track resampling interval was **+24.9 to +33.1 percentage points** on the held-out accompaniment score (exact values in the paired tables).

The live-card tie-breaker does not change the raw evidence used for practice. Relative to the same candidate without it, brief wrong interruptions fell **4,155 → 3,225** (−22.4%) and adjacent named flips **10,102 → 8,727** (−13.6%), with no change in named coverage. The initial goal of a ≥25% interruption reduction was not reached in the integrated version. **258/1,141** annotated changes had a correct name by 200 ms, up from **89/1,141** in v0.9.0; most still did not meet that latency target.

### September context

On the same GuitarSet accompaniment, the original September UI surfaced a best name on 30,402 eligible frames and matched **7,363/36,577 (20.1%)** exactly; complete triads were **3,919/10,918 (35.9%)**. Its name ranking did not use the later confidence tiers, so this compares the original emitted labels, not modern “probable” confidence. Its GADA result was **57/79**, and IDMT exact **541/880**. On GuitarSet solos it was within ±5¢ on **11,909/27,108 (43.9%)** and made **270** octave errors, versus 295 in v0.9.0 and 282 in the candidate. September returned fewer fresh frames, so the octave count alone is not a measure of overall accuracy.

## Tuner

- **GuitarSet acoustic solos:** fresh within ±5¢ of the reference contour **12,552 → 12,852/27,108 (46.3% → 47.4%)**. Near-octave errors **295 → 282**. The real acoustic gain is modest; do not equate it to the controlled stress result.
- **IDMT real electric single notes:** steady octave errors **15 → 0**, decay **95 → 10**. IDMT supplies nominal note labels, not calibrated absolute pitch.
- **MDB resynthesised bass:** in steady in-range frames, fresh readings **10,424 → 12,596**, octave errors **430 → 24**, absolute-error P99 **1,201.86¢ → 3.36¢**. One worse gross steady miss remained: approximately **−1,901¢** versus the previous maximum absolute **1,255¢**. That tail error is a reason not to claim a universal bound or ship based on the percentile alone.
- **Known-frequency calibration:** with strong stretched partials, steady gauge MAE **25.39¢ → 0.03¢**; with the same stretch plus nominal 5 dB noise, **25.34¢ → 1.25¢**. Clean steady-state accuracy and coverage were unchanged. Both were controlled stress scenarios, not claims about every guitar.
- **Relative tuning response:** [paired shifts on recorded IDMT notes](PAIRED-SHIFT.md) separately measure whether the tuner follows a known change to the same take. They cannot measure absolute pitch bias.

## Results and reproduction

[SHA ledger and preserved source objects](LEDGER.md) · [v0.9.0 evidence](baseline-v0.9.0/) · [September evidence](baseline-september/) · [candidate raw](integrated-raw/) · [candidate card](integrated-display/) · [portable engineering checks](portable-verification.txt). The [independent numerical runner](../../Scripts/benchmarks/dsp-validation/) also returned [zero regressions across 173 quick gates](runner-verified/summary.json) on the same DSP source. Native CI on this candidate is distinct from the offline evidence above, and no physical Mac/iPhone microphone testing was performed.

Dataset sources and protocol: [GuitarSet](https://zenodo.org/records/3371780), [GADA](https://gingerpianist.github.io/GADA_demo_page/), [IDMT-SMT-Guitar](https://zenodo.org/records/7544110), [MDB-stem-synth](https://zenodo.org/records/1481172), and the [original benchmark](https://github.com/winstonhuangHZ/guitar_tuner/tree/a5194f42458f9794e46d9fe2f4c2b356710102d6/reports/acoustic-2026-12-13), which describes the labels and licences. This branch contains code and measurements, not the upstream audio or reference contours.
