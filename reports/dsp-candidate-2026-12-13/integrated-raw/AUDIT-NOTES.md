# Audit notes: absolute tails and chord revisions

## What the maxima hide

The candidate reduced most misses but introduced a worse **steady** outlier on the public resynthesised electric-bass test. At 190.05 s in case 3, `AimeeNorwich_Flying_STEM_03`, the tracker went from about 248 Hz to **82.82 Hz**, near one third of the correct frequency. v0.9.0 held the previous value at that frame and returned to fresh tracking at 190.10 s; the candidate held the wrong value. This is a regression, not an ordinary error of a few cents. No threshold was fitted on this result.

Counts below use **all fresh stabilised outputs**, strict absolute-error cutoffs and no octave folding. The nested “>1,200¢” column is not the one-octave bucket: 1,199¢ is near one octave but below that cutoff; 1,901¢ exceeds the cutoff but is not near one octave. “Overlap” denotes the steady E2–E6 subset. The three cohorts overlap and should not be added. [Machine-readable counts and worst frames](mdb-tails.json).

| Cohort | Revision | Fresh | >50¢ | >200¢ | >1,200¢ | Max absolute |
|---|---|---:|---:|---:|---:|---:|
| Steady | September | 10,017 | 508 | 507 | 265 | 1,329.96¢ |
| Steady | v0.9.0 | 10,424 | 438 | 437 | 226 | 1,255.49¢ |
| Steady | Candidate | 12,596 | 27 | 27 | 13 | 1,900.80¢ |
| Overlap | September | 7,675 | 53 | 53 | 28 | 1,203.60¢ |
| Overlap | v0.9.0 | 7,961 | 55 | 55 | 28 | 1,203.60¢ |
| Overlap | Candidate | 8,007 | 27 | 27 | 13 | 1,900.80¢ |
| All in range | September | 115,296 | 35,187 | 17,239 | 4,386 | 5,473.22¢ |
| All in range | v0.9.0 | 115,700 | 31,748 | 14,189 | 3,404 | 5,473.22¢ |
| All in range | Candidate | 131,392 | 31,419 | 11,634 | 1,659 | 5,473.22¢ |

## What the live ranking changes

The temporal pass reversed 1,264 candidate raw labels across the 36,577 mapped GuitarSet frames. It corrected **661** errors, broke **237** initially correct predictions and substituted one wrong label for another in **366** cases. The net gain was **424** exact names at unchanged coverage. No absent name became present or vice versa. [Counts by stratum](temporal-delta.json).

| Measure | Candidate raw | Candidate display |
|---|---:|---:|
| Adjacent switches, both named | 10,102 / 23,418 | 8,727 / 23,418 |
| Isolated wrong middle name | 4,155 / 19,494 | 3,225 / 19,494 |
| Isolated correct middle name | 745 / 19,494 | 485 / 19,494 |
| First exact name by 200 ms | 258 / 1,141 | 258 / 1,141 |
| Two consecutive exact names by 700 ms | 495 / 1,141 | 516 / 1,141 |
| Old name carried after 250 ms | 5 / 1,141 | 5 / 1,141 |

Rates use each stage's own denominator and the same trimmed spans. A one-frame interruption is a middle name different from both neighbours. A lower number of isolated *correct* labels can reflect either spreading the correct label to an adjacent frame or suppressing a brief correct name. The paired win/loss counts are the direct measure of that trade-off. The live-card change does not apply to practice scoring.

## September provenance

[September source](https://github.com/winstonhuangHZ/guitar_tuner/tree/255e1a26846f16a5e9cfaf150d92c0ed575e432e) uses its own detector, stabiliser, noise-floor estimator, chroma and chord ranking. The archive's [practice view](https://github.com/winstonhuangHZ/guitar_tuner/blob/255e1a26846f16a5e9cfaf150d92c0ed575e432e/Sources/GuitarTunerUI/ChordPracticeView.swift#L203) shows the first candidate whenever `best` exists, even at low confidence. Accordingly the replay counts that name, not a modern retrospective evidence filter. The September evidence tags are `legacyBlank`, `legacyConfident` and `legacyUncertain`. Its zero “probable” rows are **not applicable**, not a genuine comparison of evidence tiers. The old 20 Hz pitch rhythm, odd-frame chroma updates and 8,192-sample spectrum window are preserved. The temporary Linux FFT shim and input-EQ limitations remain the same.
