# Chord classifier: development ablations

Frozen Swift classifier: `c69f36b`; guard-only: `6785e46`; base tree: `306a2de` (same detector as v0.9.0). Separate 204/204 standalone regression checks at `eafef3d`. Pre-input-EQ Linux Swift 6.0.3 using the acoustic report’s portable FFT. The spectral branch used here is the V3 algorithm (gain exponent 0.63); its development snapshot may differ in formatting from final production. No detector parameters chosen from GuitarSet 04/05, GADA or IDMT.

## 6,541 sampled development frames, not a full replay

On players 00–03 of GuitarSet 1.1.0, microphone accompaniment clips minus the upstream errata per the original report. Select frames ending at 0.25 s + 0.4 × k, each with the immediately preceding 8192 PCM samples. Retain only performed supported labels trimmed at 250/50 ms, as in the acoustic benchmark. The complete subset requires the annotation’s exact major or minor triad at the window centre. There is no history; this subsampled check **does not** assess display smoothing or live audio-device performance.

| Swift experiment | Exact / 6,541 | Named | Exact / named | Exact probable / probable | Exact complete / 2,011 | Correct genuine power / 837 | Incorrect same-root power | Exact other than major/minor/power |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Original | 1,057 | 2,777 | 38.06% | 619 / 1,298 | 654 | 206 | 725 | 100 |
| Quality + guard only | 1,252 | 3,084 | 40.60% | 808 / 1,429 | 815 | 209 | 618 | 111 |
| Spectral V3 | 2,397 | 5,101 | 46.99% | 1,813 / 2,920 | 1,290 | 422 | 753 | 398 |
| Spectral V3 + guard | 2,389 | 5,005 | 47.73% | 1,811 / 2,914 | 1,287 | 420 | 749 | 395 |
| Spectral V3 + guard + quality | 2,608 | 5,131 | 50.83% | 1,995 / 2,998 | 1,446 | 382 | 537 | 417 |

**Trade-off.** The quality pass alone gained 3.0 points, below the 5-point standalone target. Combined improvement was 23.7 points, mostly from spectral analysis. On top of spectral V3, adding quality and the guard recovered 156 complete triads and reduced incorrect same-root powers by 216 but cost 40 true power matches and increased raw label coverage. Probable precision improved; wrong probable counts are still higher than the original (1,003 vs 679).

**Controls.** On 2,487 sampled solo frames with a single sustained annotated pitch (other brief or partial events may coexist), V3 named 235, V3+guard named 211, V3+guard+quality named 220; probable 113, 107, 107 respectively. On the spectral agent's synthetic probes, V3 → combined recovered faint thirds from 351 to 400/400, preserving 46/46 library, 92/92 ±20-cent, 226/230 variable voicing, 200/200 bare fifths, 200/200 single rejections and 100/100 noise rejections. The separate classifier tests exercise profile-space distinctions: a deliberately weak third at 25% of maximum stayed tentative in the balanced power-chord fixture, but a stronger 27% third could become probable. A C–E–A shell is ambiguous between C6 and Am/C, not a unique C6 label; the test requires tentative evidence there. No claim of universal performance or calibrated posterior probability.
