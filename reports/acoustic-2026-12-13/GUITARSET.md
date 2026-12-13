# Acoustic performance replay: GuitarSet

**13 December 2026 · Guitar Toolkit v0.9.0 · [`9a1c23b`](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66)**

In passages with one sustained note, the tuner tracked within half a semitone on **87.7%** of eligible frames, but within five cents on only **46.3%**. The chord detector returned a name on **41.9%** of eligible accompaniment frames. Only **37.5% of those names** agreed with the annotated root and quality. These are **offline detector results**, not measurements of a live Mac or iPhone.

## Tuner: solo performances

Of 109,596 analysis frames, 27,108 qualified for single-note scoring. We count held or missing readings as misses. Absolute cents errors use fresh readings only.

| String played | Frames | Fresh | ±5¢ | ±50¢ | Median error | Octave misses |
|---|---:|---:|---:|---:|---:|---:|
| 6 (E) | 834 | 94.7% | 49.8% | 85.1% | 4.5¢ | 2 |
| 5 (A) | 1,927 | 96.4% | 39.8% | 86.9% | 6.5¢ | 4 |
| 4 (D) | 6,250 | 95.1% | 46.5% | 85.6% | 5.1¢ | 114 |
| 3 (G) | 8,079 | 98.6% | 53.4% | 89.9% | 4.3¢ | 44 |
| 2 (B) | 6,468 | 97.4% | 32.9% | 88.5% | 8.1¢ | 36 |
| 1 (E) | 3,550 | 96.5% | 57.0% | 86.0% | 3.8¢ | 95 |
| **All** | 27,108 | 97.0% | 46.3% | 87.7% | 5.3¢ | 295 |

- **Fresh within ±5¢:** 12,552/27,108 (46.3%); within ±10¢: 17,796/27,108 (65.6%); within ±50¢: 23,772/27,108 (87.7%). Across players, ±50¢ ranged from 84.5–90.2%.
- **Dropouts and large misses:** 785 held, 37 absent. Of the 26,286 fresh readings, the 90th percentile absolute error was 47.2¢; 295 were within 50¢ of one octave above or below the reference.
- **Per note:** 5,908/6,633 (89.1%) eligible note events had at least one fresh ±50¢ match. One hit does not imply a steady reading. String labels refer to the annotated playing string, not necessarily its open note.

A five-cent disagreement here can reflect vibrato, contour uncertainty or stabiliser delay. It is not a calibrated measurement against a stationary tuning reference. Recheck the largest jumps on isolated plucks before changing the gate or median filter.

## Chord detector: accompaniment

Of 54,112 analysis frames, 47,841 fell inside trimmed chord spans. The exact-label comparison covered 36,577 frames in 1,559 spans; 11,264 interior frames were excluded because their quality was outside the mapping. “Named” means tentative or probable. “Root” and “Exact” divide by **all eligible frames**, including abstentions; the last column divides by named frames only.

| Reference subset | Frames | Named | Root | Exact | Exact if named |
|---|---:|---:|---:|---:|---:|
| All mapped labels | 36,577 | 41.9% | 31.5% | 15.7% | 37.5% |
| Major | 16,614 | 46.3% | 38.2% | 19.3% | 41.7% |
| Minor | 5,305 | 44.5% | 32.7% | 13.1% | 29.4% |
| Power | 3,820 | 39.1% | 28.7% | 26.1% | 66.7% |
| Dominant seventh | 2,884 | 39.1% | 24.7% | 7.2% | 18.5% |
| Major seventh | 2,664 | 29.0% | 21.2% | 10.3% | 35.6% |
| Minor seventh | 2,145 | 33.4% | 18.2% | 7.0% | 20.9% |
| Major/minor, full triad active¹ | 10,918 | 63.4% | 53.1% | 30.5% | 48.1% |

¹ Diagnostic subset of the major/minor rows: the pitch classes of the overlapping note annotations, rounded to semitones, must equal the triad exactly at the centre of the 8,192-sample window. The broader sheet-derived spans can include rests, sparse voicings, arpeggios and partial strums. Even on this subset, only 3,327/10,918 (30.5%) frames matched exactly.

- **All mapped labels:** 5,748/36,577 (15.7%) exact. Player-specific exact rates ranged from 13.4–17.9%. Abstentions comprised 1,739 no-signal and 19,496 insufficient-evidence frames.
- **Evidence tiers:** 3,413/7,263 (47.0%) probable names and 2,335/8,079 (28.9%) tentative names were exact. A high evidence tier is not a calibrated probability.
- **Common error:** 4,306/9,594 (44.9%) wrong names called a non-power chord a power chord on the correct root. Before lowering the reporting threshold, investigate how the detector weighs a quiet third relative to a doubled root and fifth. Compare with native EQ on the same files.

## Data and scoring

[Q. Xi, R. M. Bittner, J. Pauwels, X. Ye and J. P. Bello, *GuitarSet: A Dataset for Guitar Transcription* (ISMIR 2018)](https://zenodo.org/records/1492449). [GuitarSet 1.1.0](https://doi.org/10.5281/zenodo.3371780), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Derived metrics only. The [authors’ recording notes](https://guitarset.weebly.com/) describe six players, five styles and the reference microphone. We used mono microphone recordings, not the hexaphonic pickup audio. The labels derive from separate strings; performed chord spans and roots also rely on the lead sheet. This is agreement with imperfect annotations, not expert adjudication of each frame.

- All 180 solos and 177 accompaniments, approximately three hours. Excluded [two timing errors](https://github.com/marl/GuitarSet/issues/5) and [one duplicate-note file](https://github.com/marl/GuitarSet/issues/4). No training or threshold tuning. Pooled counts weight long notes and tracks more heavily. Overlapping windows are correlated.
- **Pitch:** chromatic mic profile, 20 Hz. At frame end *t*, require exactly one annotated note overlapping [*t* − 150 ms, *t* + 25 ms] and covering that whole interval. Use its nearest voiced contour sample within 6 ms (reject if nearest point unvoiced). Compare the stabilised frequency with that instantaneous reference using 1,200 × log₂(estimate/reference); no octave folding or retrospective time shift. The future margin selects labels only; the detector sees only past audio.
- **Chords:** standard guitar, 10 Hz. Use the *performed* annotation, trimming 250 ms after each boundary and 50 ms before the next. Ignore inversions; match normalised root and quality, including (1,5) → power and maj(2) → add9. Do not force unsupported alterations into simpler labels. No credit for hidden candidates or post-hoc voting.
- **Scope:** unchanged Swift pitch tracker, evaluator, chroma analyser and chord detector on original 44.1 kHz PCM, with fresh state per excerpt. No normalisation, device capture, AVAudioUnitEQ, ring scheduling, UI or room tests. On Linux the repository’s non-Accelerate spectral path returns no bins, so the build script supplies a temporary radix-2 FFT in that path only. The original Hann window is retained. Against NumPy on deterministic test vectors of 2,048, 4,096 and 8,192 samples, maximum bin error divided by peak magnitude was below 1.9 × 10⁻⁷. This checks FFT arithmetic, not Apple implementation equivalence.

## Reproduce

From a checkout containing these [scripts](../../Scripts/benchmarks/acoustic/) and the same detector sources as the pinned revision, put the unmodified `annotation.zip` and `audio_mono-mic.zip` in an external folder. The scorer checks both publisher MD5 hashes. Tested with Swift 6.0.3, Python 3.12 and NumPy 2.3.5 on Linux x86-64. No network access is needed after downloading the archives.

```sh
scripts=Scripts/benchmarks/acoustic
bash "$scripts/build.sh" . /tmp/gt-replay
python3 "$scripts/acoustic.py" /tmp/gt-replay /path/to/GuitarSet --jobs 4 > /tmp/gt-results.json
```

[Full counts by player, string, chord quality and evidence](guitarset.json). Two independent full replays with four and six workers produced identical JSON. On macOS the build script selects the original Accelerate implementation instead; those results may differ.
