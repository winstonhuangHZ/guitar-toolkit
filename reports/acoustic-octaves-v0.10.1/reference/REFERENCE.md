# What the microphone actually contained

**Guitar Toolkit v0.10.0 · GuitarSet 1.1.0 · offline chromatic replay.** The 270 fresh, stabilised one-octave misses are 116 note events in 77 clips, not 270 independent mistakes. A 50 ms hop creates overlapping observations. All misses remain scored, including one striking reference conflict. None of the 270 trailing detector windows contained a second voiced string in the JAMS contours. That does **not** make the microphone signal monophonic.

The release tag is `83f2309af701725fc952d01a6c5bc7921a466c8c`. The census used the source-identical DSP at `86d0b33b3e0a5ee5cf34a5907716a95d14114d01`. This is a post-hoc forensic audit, not a new pitch estimator or a score correction.

| Direction and evidence | Frames | Events | Clips |
|---|---:|---:|---:|
| High: peak near annotated fundamental survives both windows | 75 | 26 | 19 |
| High: fundamental unresolved at this threshold | 6 | 4 | 4 |
| Low: strongest qualifying lower peak near half the reference | 39 | 15 | 14 |
| Low: strongest qualifying lower peak elsewhere | 112 | 60 | 50 |
| Low: no strong consistent lower peak | 37 | 24 | 19 |
| Low: contour disagrees with its own event by an octave | 1 | 1 | 1 |

Rows partition **frames** only. Events can span categories; one spans both directions. [Every frame](reference.csv) joins the detector ledger by clip and time. Blank peak fields mean no qualifying peak, not zero energy. The first two rows concern a spectral peak near H1, not inferred audibility; its median level in the first row was −15.58 dB relative to the dominant peak of the short window. All 37 low misses without a strong lower peak had a measurable H1. These are plausible detector failures, not proof that the recording had only one source.

## Specificity check

Within each note event and direction, pair the first octave error to the nearest eligible fresh reading within 50 cents of its own contour, breaking ties earlier. There were 82 such pairs out of 117 event-directions. The [pair table](controls.csv) retains the other 35 with blank controls.

- **Low:** a strong lower component was present on 44/62 errors versus 19/62 controls. It appeared only on the error side in 26 pairs, only on the correct side in one, on both in 18, and on neither in 17. In the 18 with both, it was relatively stronger on 17 errors (median paired change +4.53 dB). These peaks need not have the same frequency. Low energy is a useful warning, not an automatic veto.
- **High:** in 17/20 pairs the annotated fundamental survived on both sides. It was relatively weaker on the error side in 14 of those 17 (median paired change −2.22 dB). In two additional pairs only the correct side had H1, and one had neither. Check weak fundamental and odd harmonics before accepting a higher register; do not halve on a single weak peak.

This is a diagnostic comparison of the same notes, not an unbiased estimate of predictive value. Nearby windows often overlap; changing dynamics, signal level and tracker history remain confounders.

## Selected witnesses

The [GuitarSet authors](https://guitarset.weebly.com/) used a separate microphone and a hexaphonic pickup. Nine deliberately selected clips from the [original six-channel archive](https://zenodo.org/records/3371780) cover 104 flagged frames, including long clusters and the contour conflict. Of these, 60 have a strong lower component and **23** have corroborating energy substantially stronger on a different pickup channel. The raw pickup has bleed: this is channel evidence, not proof of another intentional pluck. These selected proportions are not population estimates.

- **Strong competing-channel evidence.** In `02_SS3-98-C_solo:3:2` all seven errors have a separate ~147 Hz peak despite an annotated ~262 Hz note and a reading near 131 Hz. At 14.45 s that lower peak is 25.56 dB stronger on string 4 than on annotated string 3. The interfering peak is *not* the octave the detector reports.
- **Harmonic dominance.** All 19 errors in `02_Rock1-90-C#_solo:4:24` retain H1. At 13.95 s the mic shows ~175 Hz at −14.11 dB, while the annotated pickup channel peaks near 351 Hz. Evidence for the lower register remains despite a dominant second harmonic.
- **Genuine ambiguity.** In `02_Rock1-130-A_solo:4:38` all 16 errors have a strong half-frequency component. At 21.05 s the 110 Hz peak sits only 3.84 dB below 221 Hz on the mic. That lower peak is not localised confidently to a separate string by this check. Blindly doubling risks missing real bass notes.
- **Reference conflict, not a relabel.** At `03_SS3-98-C_solo:1:4`, 3.90 s, the contour reaches 999.237 Hz against a same-event voiced median of 496.896 Hz. The microphone peaks near 495 Hz with a 989 Hz partial. The raw string 1 channel peaks near 990 Hz while string 2 peaks near 494 Hz. The contour rises to 3,284.25 Hz by 4.06 s, but the mic remains dominated near 495 Hz at 4.10 s. The intended note cannot be established from these signals alone. Keep the error in the benchmark; do not teach a tuner to follow the ramp.

## How to repeat

Use [Q. Xi et al., GuitarSet: A Dataset for Guitar Transcription, ISMIR 2018](https://guitarset.weebly.com/uploads/1/2/1/6/121620128/xi_ismir_2018.pdf), [Zenodo 3371780](https://doi.org/10.5281/zenodo.3371780). No recordings are distributed. Start in the directory containing the verified `annotation.zip` and `audio_mono-mic.zip`. Set `REF` to the absolute directory holding these scripts and the manifest, `CENSUS` to the CSV from `eligible.py` (or its equivalent ledger), `REPLAY` to the directory of solo frame logs and `CACHE` to a scratch directory **outside** the repository. Include the directories of `eligible.py` and `acoustic.py` on `PYTHONPATH` for the controls. Use Python 3.10+, NumPy and SciPy (audit: NumPy 2.3.5, SciPy 1.17.0).

```sh
# Optional: these ranges total 71,060,772 bytes. curl must support HTTP ranges.
python "$REF/fetch_pickups.py" "$CACHE"
python "$REF/reference.py" "$CENSUS" . reference.csv --pickups "$CACHE"
python "$REF/pairs.py" "$REPLAY" controls.csv
```

For the mic-only results skip the first command and the `--pickups` argument. [Manifest](pickup-manifest.txt) columns: original ZIP member, inclusive start, exclusive end, publisher central-directory CRC32, locally measured decompressed SHA-256. Full reads of the nine members passed their ZIP checksums. The entire 3.2 GB ZIP was **not** fetched or verified.

**Thresholds.** Use raw 44.1 kHz audio, remove each window mean, Hann taper and zero-pad to 65,536 samples. The grid is a sampling aid, not a resolution claim. Require local peaks in 45–4,000 Hz with ≥6 dB prominence, ≥−24 dB relative to the strongest eligible peak, consistent within the larger of 3 Hz and 1.5% across the trailing 4,096 and 6,615 samples (92.9 and 150 ms). H1 must be within 50 cents of the scored reference in both windows. Select the strongest short-window matching lower peak below 85% of the reference and ≥−18 dB in both windows; “near half” additionally requires both frequencies within 50 cents of half. The event's voiced contour median, not nominal MIDI, flags a one-octave discrepancy within 50 cents before direction classification. For pickup corroboration, compare the long-window low component with a local peak of ≥6 dB prominence within the same 3 Hz/1.5% tolerance on another channel. Require ≥−30 dB relative to the strongest in-band hex magnitude and ≥6 dB above the annotated channel at that bin. All cutoffs are descriptive, not calibrated probability or release thresholds.
