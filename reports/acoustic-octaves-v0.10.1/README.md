# Investigating acoustic octave errors for v0.10.1

**Candidate only.** This branch compares the shipped v0.10.0 (`83f2309af701725fc952d01a6c5bc7921a466c8c`) with the tested DSP candidate (`b891c8dfc189bfdda9a01107c89f4ca2be7a4473`). No chord algorithm changes. Benchmarks replay recorded files without Apple input EQ or physical hardware.

## Every baseline case

The [270-row ledger](release-v0.10.0-cases.csv) enumerates every fresh near-octave error in the published GuitarSet acoustic tuner protocol: **116 notes in 77 recordings**, not 270 independent mistakes. There were 81 high and 189 low. The raw estimate was already near an octave wrong in 267 rows. The other three raw estimates were also grossly wrong, just outside the scoring band. No fresh baseline octave error began from a correct raw F0.

| Direction and detector path | Frames |
| --- | ---: |
| Higher: the first qualifying period won despite a longer period near the reference | 81 |
| Lower: a near-reference shorter period was admitted but fell below the 85% peak criterion | 143 |
| Lower: no admitted peak near the reference period | 33 |
| Lower: explicit doubled-period override selected instead of the short-period candidate | 13 |

The trace-only build matched the release's ordinary 12 output columns on all 49,261 frames across the 77 affected clips. These are detector decisions, not claims of acoustic cause. A separate [microphone and pickup audit](reference/REFERENCE.md) checked every row. The annotated fundamental was visible across both analysis windows in **75/81** higher errors. Among 62 matched lower-error/correct pairs from the same notes, a strong competing lower component appeared in **44 errors vs 19 correct readings**. In selected original pickup files it sometimes localised to a different string. Other cases were ambiguous, and one reference contour conflicted with the mic and surrounding note. All cases remain scored. No global octave correction was applied to the labels.

## Three targeted changes

1. **Coherent odd partials.** When two periods compete, verify more than one independent odd partial before dropping the estimated octave. Veto mirrored sidebands consistent with amplitude modulation.
2. **Measured continuity on a weak lower switch.** With an established upper note, allow the tracker to use an actually measured alternate period briefly when the lower proposal lacks independent attack or odd-partial support. Do not change the recorded raw estimate or feed the alternate into the noise gate.
3. **Re-centre the tuner on two agreeing nearby notes.** Smaller fret changes do not linger in the older median. Genuine large changes are not subjected to that nearby-note delay.

## Paired retest

| Same scoring population | v0.10.0 | Candidate |
| --- | ---: | ---: |
| GuitarSet pooled near-octave frames (27,108 eligible) | 270 | **186** (−31.1%) |
| Players 04–05 reserved for this candidate (10,096 eligible) | 126 | **104** (−17.5%) |
| Pooled annotated note events affected by octave errors | 116 | **86** |
| Pooled fresh estimates within 5¢ of the contour | 12,852 | **13,286** |
| Pooled fresh estimates within 50¢ of the contour | 23,807 | **24,222** |
| Pooled fresh coverage | 26,270 | 26,261 |
| Pooled median / P90 absolute difference on fresh readings | 5.16¢ / 46.01¢ | **4.91¢ / 36.54¢** |

[Original and introduced octave outcomes](runs/octave-outcomes.csv) list all 272 cases. Of the 270 originals, **84** moved within 50¢ (including 61 within 5¢), **184** stayed in the octave band, **one** became held, and **one** became another large miss. The candidate introduced **two** octave errors at formerly non-octave frames. Relative to the baseline, 453 eligible frames gained a ±50¢ match and 38 lost one. Two notes contributed 28 of the 84 corrections. The largest gains were on higher errors: **68/81** corrected versus **16/189** lower errors. On reserved players, **19/24** higher and **3/102** lower errors moved within ±50¢. The reserved-player reduction **missed the predeclared 20% stretch target** (104 vs target ≤100), despite a net accuracy and coverage improvement. Do not optimise the thresholds to those four frames.

- **Real acoustic controls:** for 234 isolated notes, fresh nominal matches improved **1,962 → 1,991/2,804** early and **2,627 → 2,668/3,510** late. Eight formerly correct late frames were lost. Nominal labels are not calibrated cents. In 36 constructed open-to-12th and reverse transitions made from those acoustic clips, onset and lock times were unchanged; stale prior-octave observations fell **12 → 9**.
- **Recorded transitions:** 260/292 large adjacent GuitarSet changes acquired by 250 ms on both versions; the five direct octave changes are a small subset (4/5 on both). For 1–2 semitone changes, prompt acquisition rose from **1,527 → 1,585/1,738**.
- **Independent synthetic octave changes:** 240 paired cases covered both directions, two sample rates, overlap, weak partials, level and noise. Two-frame lock by 250 ms rose from **212 → 231** cases. These synthetic controls do not replace the real acoustic scores.

[Paired outcomes](runs/paired.json) · [Changed-frame table](runs/paired.csv.gz) · [Breakdown by audio evidence](runs/evidence.json) · [Octave transition controls](runs/switches.json) · [11,524 portable checks](runs/portable-checks.txt) and [173 independent numerical gates](runs/summary.json) passed. See the [frozen protocol](PROTOCOL.md) and [replay instructions](replay/METHOD.md). No audio is redistributed. This is evidence for review, not a release decision or a universal reliability claim.
