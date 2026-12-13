# Tuner calibration with known frequencies

**Source under test:** Guitar Toolkit v0.9.0 ([`9a1c23b`](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66)) versus the [25 September baseline `255e1a2`](https://github.com/winstonhuangHZ/guitar_tuner/commit/255e1a26846f16a5e9cfaf150d92c0ed575e432e). This is software replay with a mathematical frequency reference, not calibration of an Apple device's microphone or clock.

**Result:** v0.9.0's clean steady-state tuner gauge was within **0.05¢** on all 2,184 clean decaying-pluck frames (unrounded stabilised maximum **0.028¢**). At a nominal steady-state SNR of 15 dB, gauge **P95 / P99 / max were 1.55¢ / 2.60¢ / 3.45¢**; the same clips' late decay reached 11.75¢. An intentionally severe inharmonic stress condition produced a systematic sharp reading. There is no single application-wide error bound.

## Conditions and results

Gauge statistics include the shared main gauge's one-decimal rounding, reproduced from both versions' formatting code. They include only fresh output for the error distribution, while the within-5¢ numerator additionally requires the correct displayed note and divides by all opportunities.

| v0.9.0 steady condition | Fresh | Signed bias | MAE | Median abs | RMSE | P90 | P95 | P99 | Max abs | Within 5¢ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Pure sine | 2,184/2,184 | 0.00 | 0.022 | 0.00 | 0.033 | 0.05 | 0.05 | 0.05 | 0.10 | 2,184/2,184 |
| Clean decaying pluck | 2,184/2,184 | 0.00 | 0.021 | 0.00 | 0.033 | 0.05 | 0.05 | 0.05 | 0.05 | 2,184/2,184 |
| Weak fundamental, periodic | 1,092/1,092 | 0.00 | 0.021 | 0.00 | 0.033 | 0.05 | 0.05 | 0.05 | 0.05 | 1,092/1,092 |
| Quiet, −45 dBFS peak | 1,089/1,092 | 0.00 | 0.021 | 0.00 | 0.033 | 0.05 | 0.05 | 0.05 | 0.05 | 1,089/1,092 |
| Background noise, nominal 15 dB | 1,092/1,092 | −0.03 | 0.495 | 0.35 | 0.720 | 1.15 | 1.55 | 2.60 | 3.45 | 1,092/1,092 |
| Stretched partials, no noise | 1,092/1,092 | +25.39 | 25.391 | 25.30 | 25.506 | 28.80 | 29.25 | 29.70 | 30.20 | 0/1,092 |
| Stretched partials + nominal 5 dB | 1,092/1,092 | +25.34 | 25.345 | 25.85 | 25.626 | 29.65 | 30.62 | 32.20 | 34.70 | 0/1,092 |

- **Attack vs sustain.** Clean-pluck gauge max was 4.35¢ during the first 250 ms, versus 0.05¢ after settling. The sine's sharp onset produced a larger transient error (45.60¢), despite being an excellent steady reference. At nominal 15 dB SNR, steady gauge counts within **0.5 / 1 / 2 / 3 / 5¢** were **725 / 937 / 1,066 / 1,087 / 1,092** out of 1,092; the noise continues as the string signal decays. The largest v0.9.0 raw outlier across sounding windows was 52.13¢; gauge max was 45.60¢ (sine attack). These maxima are only for this finite corpus. No v0.9.0 fresh error was within 50¢ of an octave or integer multiple of an octave in this corpus.
- **The estimator and gauge are different.** Clean-pluck steady raw / stabilised / unrounded target-deviation MAE were 0.0069 / 0.0046 / 0.0046¢ (rounded here). At nominal 15 dB, stabilisation improved raw → stabilised P95 from 3.15¢ to 1.54¢. The rounded gauge P95 was 1.55¢. Stabilisation can suppress noise but takes time to let go of attack estimates.
- **Quiet-note regression comparison.** The versions were effectively identical on the clean and noisy-but-loud steady lanes. The useful change was quiet-note availability: steady fresh gauge coverage was **1,089/1,092 (99.7%)**, versus **180/1,092 (16.5%)** in September. Quiet late-window coverage was **596/1,596 (37.3%)** versus **0/1,596**. This does not say that gain calibration fixes all physical quiet-input cases. The September combined-stress case also had one fresh reading about two octaves wrong (~2,393¢) during the decay. Both builds retained some stale readings in the defined post-offset window, which are not counted as fresh. Reproducible witnesses: case **640** (48 kHz, F♯1 sine, −4.4¢) yielded the v0.9.0 +45.60¢ gauge attack error at 0.55 s; case **665** (48 kHz F♯1 under combined stress) yielded its +52.13¢ raw error at 2.10 s; case **485** (48 kHz, DADGAD A3, +0.35¢) yielded the September −2,393.35¢ gauge outlier at 2.30 s.
- **Acquisition and jitter.** Clean plucks acquired on all 168 clips, P50/P90 both 100 ms on the 50 ms offline clock. The v0.9.0 quiet lane acquired on all 84, P50/P90 100/150 ms. The inharmonic-only stress lane acquired on 0/84 within the ±5¢ criterion even though it returned readings. Steady gauge jitter P50/P90 was 0.00/0.05¢ on clean plucks, 0.41/0.97¢ with nominal 15 dB noise, and 2.50/2.61¢ on stretched partials. Low jitter can coexist with large sustained bias.

## Corpus and scoring protocol

- **756 three-second clips**, each replayed against both revisions (90,720 scheduled frames total). Standard E on all six open pitches, selected DADGAD, Drop C, and 8-string F♯ standard pitches (12 preset/pitch combinations). Seven offsets: −17.3, −4.4, −0.35, 0, +0.35, +1.7, +13.25¢ at A4 = 440 Hz. Pure and normal plucked controls use both 44.1 and 48 kHz; other conditions rotate those rates deterministically. Each case restarts state. There is no cross-clip/comparison learning.
- **Reference:** the frequency used to generate the signal is `440 × 2^((MIDI−69)/12 + detune/1200)`. The MIDI entry defines the tuning target, not the measured truth. The actual sampled sine phase is generated at the exact detuned frequency. Up to 12 partials have faster decay at higher harmonic index, a 6 ms ramp and a seeded percussive transient. Stretched partials use `fₖ = k × F₀ × √((1+B k²)/(1+B))` with B = 0.0007, preserving exact F₀ and making higher partials deliberately sharp. This is a sensitivity probe, **not** a claim that this B represents typical acoustic guitars. Synthetic room noise combines short-correlated noise and 50/100 Hz components; SNR is set from the signal RMS at 350–750 ms after onset against full-clip noise RMS.
- **Phases:** scheduled 50 ms frame ends; before/on onset 0.50 s is pre-roll; after onset to 250 ms is attack, 250–450 ms is settling, 450–1,050 ms is steady, and the later frames up to offset 2.50 s are decay. Reported windows refer to the end of the trailing analysis frame. No future audio is used. Sine has no true decay; its late-window stats serve as a cross-check.
- **Errors:** signed `1200 log₂(estimate/F₀)` for raw and stabilised. Deviation error is reported cents minus `1200 log₂(F₀/displayed target Hz)`; the gauge adds the same one-decimal rounding used by the app. A wrong target remains in the conditional numerical error table but does not count towards application-side threshold success. Octave buckets count within 50¢ of ±1, ±2, ±3 or ±4 octaves and are not octave-folded out of the errors. Held values are excluded from fresh stats. Full threshold success counts can be divided by eligible frames (including dropouts) or by fresh frames; raw rows retain holds, wrong targets and no-value output.
- **Tracking:** acquisition is the end time of the second of two successive fresh frames within 5¢, minus true signal onset; target also has to match in the gauge/deviation lanes. Unacquired clips are reported separately, not set to an arbitrary latency. Sustain jitter is clip-wise sample SD of fresh steady signed errors within 50¢ (and correct target for the gauge), at least four samples, then P50/P90 over those clips. This measures variation, not bias, and does not count masked dropouts as good.
- **Scope:** direct PCM before input EQ, using the unchanged pitch detector, evaluator and each version's own acquisition/sustain logic. No FFT/chord code is needed in the precision replay, nor any synthetic replacement of the detector. No microphone clock, AVAudioEngine EQ, real-time buffering or frame delivery, reference hardware, desktop/UI timing, rounding locale or acoustic room validated. Conditions are not weighted by how often players encounter them. Adjacent frames share audio; do not interpret them as independent samples.

## Reproduce

Scripts are in [Scripts/benchmarks/precision](../../../Scripts/benchmarks/precision/). Requires Swift 6 (Linux linker: `lld`), Python 3.12 and NumPy 2.3.5 as tested. Use clean source checkouts at the two exact commits cited above, not a checkout that already includes future DSP changes.

```sh
scripts=Scripts/benchmarks/precision
bash "$scripts/build-precision.sh" /path/to/v0.9.0 /tmp/gt90 v0.9.0
bash "$scripts/build-precision.sh" /path/to/255e1a2 /tmp/gtsep september
python3 "$scripts/calibration.py" /tmp/gt90 /tmp/gtsep /tmp/gt-cal
python3 "$scripts/shard-results.py" /tmp/gt-cal
```

Pass `--emit-pcm /tmp/gt-signals` to regenerate and retain the original Float32 little-endian mono input, at the sample rates in the manifest. The [calibration manifest](calibration-manifest.csv), [complete summary by release, condition, phase and stage](calibration-summary.json) and [compressed per-frame results](calibration-raw/) contain the numerical evidence, including metrics absent from the example table. Replays with eight and six workers produced byte-identical manifests and per-frame shards.
