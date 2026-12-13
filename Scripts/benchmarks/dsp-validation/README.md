# DSP validation

**Did a change improve detection, or just stop reporting difficult notes?** Compare two committed versions on identical inputs, retain raw observations, and examine precision *and* coverage. This is a standalone measurement tool. It does not call GuitarTunerChecks, alter the app, run the existing test workflow, or count unit-test passes as accuracy.

## One command, offline

From a full clone with the release tag, Git, Bash, Swift 6, Python 3.12 and NumPy (tested with 2.3.5; Linux also needs lld):

```sh
python3 Scripts/benchmarks/dsp-validation/run.py --baseline v0.9.0 --candidate HEAD \
  --out "/tmp/dsp-$(git rev-parse --short HEAD)-$(date -u +%Y%m%dT%H%M%SZ)" --gate
```

Use a persistent location instead of /tmp for permanent archives. Every run requires a **new** directory. A collision fails, never replaces an earlier run. Only committed Sources/GuitarTunerKit files are built, from temporary Git archives. Identical source trees share a build. Commit changes before comparing; run only trusted commits. No network requests, microphone, recordings or app installation are needed for this quick lane. The command compiles optimised Swift probes, which can take several minutes.

- Defaults: [v0.9.0](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66) vs HEAD. An additional [September baseline](https://github.com/winstonhuangHZ/guitar_tuner/commit/255e1a26846f16a5e9cfaf150d92c0ed575e432e) uses its historical pitch APIs **only** at that exact SHA. September supports calibration and optional IDMT, **not** chord or GuitarSet comparisons. It is historical context, not a second gate. Use --skip-september when its history is unavailable, or --baseline 255e1a2 to gate directly against that pitch baseline. Other refs must support the v0.9.0 replay interface.
- **0** completed (report-only unless --gate); **1** one or more metrics regressed with --gate; **2** invalid inputs, compile or replay failure. Only a completed run has summary.json. See the regressions list even if not gating.
- manifest.json captures the resolved commit IDs, runner HEAD, script SHA-256s, toolchain, run type and input hashes. summary.json adds baseline, candidate, signed delta (candidate minus baseline), unit, better direction, tolerance and regression flag per metric, with September in historical_comparison. Keep the entire directory together, including calibration-manifest.csv, calibration-frames.csv.gz, calibration-summary.json and chords.csv. The runner ships **no audio**.
- To test benchmark accounting alone: `python3 Scripts/benchmarks/dsp-validation/test_metrics.py`.

## What is measured

The [original probes and methodology](https://github.com/winstonhuangHZ/guitar_tuner/tree/a5194f42458f9794e46d9fe2f4c2b356710102d6/Scripts/benchmarks) are reused here, with revision-neutral labels, temporal chord outputs when supported and explicit timing checks. All results are offline, before Apple input EQ. On macOS the acoustic probe uses Accelerate. On Linux it substitutes a temporary radix-2 FFT for the unavailable Accelerate path, retaining the production Hann window and verifying 2,048/4,096/8,192-bin transforms against NumPy (max absolute bin error / peak < 1e-5). Do not infer live microphone, hardware latency, Apple FFT parity or UI performance.

**Tuner calibration.** The quick grid has 84 deterministic signals (12 notes/preset pairs × seven conditions); --full uses the original 756-case grid. Both cover standard, DADGAD, drop C and eight-string presets; 44.1/48 kHz; fractional detuning; sine, pluck, weak fundamental, stretched partials, quiet, 15 dB room and 5 dB stress. Quick and full use different case-index seeds: compare within a run, not between lanes. Ground truth is the generated first partial. Error is 1,200 × log₂(estimate/reference) cents. Read bias, MAE, RMSE, percentiles, extremes, octave counts and ±0.5/1/2/3/5-cent hits separately by stage (raw, stabilised, target deviation, rounded gauge) and phase. Errors condition on fresh readings; hits divide by **all** eligible frames, held/missing readings miss and incorrect targets cannot pass the display/gauge threshold. The first 0.5 s measures pre-signal false detections; the tail can contain held notes. Acquisition requires two consecutive ±5-cent readings; jitter is the sample standard deviation of at least four steady inliers within 50 cents.

**Chord controls.** Six roots × two strum variants × major/minor/power/single, plus silence and white noise (50 clips). A second voicing variant detunes individual strings slightly and attenuates the third. Score exact root + quality, wrong power names and false chord names over 0.85–2.50 s; report adjacent named pairs and switches separately. The raw detector and listening-card temporal ranking are separate; pre-tracker builds pass through raw names. These controlled signals are not evidence of generalisation to recordings.

## Optional recordings

Supply local files; no downloader or bundled dataset. Add either or both flags. IDMT also needs SciPy. Use --jobs to cap concurrent clips.

```sh
python3 Scripts/benchmarks/dsp-validation/run.py --full --guitarset ~/data/guitarset \
  --idmt ~/data/IDMT-SMT-GUITAR_V2.zip --jobs 4 --out ~/results/dsp-comparison-01
```

- **GuitarSet** ([Xi et al., 2018; v1.1.0, CC BY 4.0](https://doi.org/10.5281/zenodo.3371780)). Supply unmodified annotation.zip and audio_mono-mic.zip. Both publisher MD5s are checked. Players 00–03 are development; only add --holdout after freezing the candidate to score 04–05 separately. Repeated access is no longer a blind test. Three known problematic accompaniment tracks are excluded. Compare sustained monophonic notes to voiced string F0 contours, not MIDI. Compare raw chords with supported performed labels, trimming 250 ms after onset and 50 ms before the next chord. Report full sounding triads separately. Card and raw outputs are retained in per-clip compressed CSVs. These are annotation agreements, not calibrated reference frequencies.
- **IDMT-SMT-Guitar V2** ([Kehling, Männchen & Eppler, Fraunhofer IDMT; CC BY-NC-ND 4.0](https://doi.org/10.5281/zenodo.7544110)). Noncommercial evaluation; retain any processed audio privately. The script verifies exactly 312 single-note WAV/XML pairs against a digest derived from the [published hashes](https://github.com/winstonhuangHZ/guitar_tuner/blob/a5194f42458f9794e46d9fe2f4c2b356710102d6/reports/acoustic-2026-12-13/precision/idmt-sources.csv), not the entire ZIP. It accepts a subset archive with the same paths and bytes. For each sorted XML path, hash the XML then corresponding WAV: feed each UTF-8 path, NUL byte and binary SHA-256 to one SHA-256. Replay paired band-limited shifts ±0.1/0.5/1/2/5/7/10/25 cents, or add --cents 7 for ±7 alone. paired-shift.csv and paired-shift.json show change in steady estimates minus the realised shift. Missing pairs do not count as hits. This measures **relative** tracking: a consistently biased tuner can still pass. MIDI is a nominal note guard, never sub-cent truth.

## Regression policy

Thresholds are engineering review triggers, not significance tests. Frames within a clip are correlated. Check raw counts and confidence in the relevant cohort before drawing conclusions; there is no weighted score. A previously defined metric becoming unavailable counts as a loss. Only deterioration **greater** than these tolerances flags:

| Cohort | Tolerance (pp = percentage points) |
|---|---|
| Tuner, by condition and raw/stable/gauge stage | Coverage and ±5¢ hit rate: 2 pp steady, 5 pp attack/decay. Steady sine and pluck: ±1¢ hit rate 2 pp and RMSE 0.1¢. |
| Tuner tracking | Pre-signal stable false detections 2 pp; acquisition rate 5 pp; acquisition P90 50 ms. |
| Synthetic chords, each stage and quality | Exact and erroneous power rates 3 pp; false names on single notes or negatives 2 pp. |
| GuitarSet, each split independently | Exact chord, complete triad, fresh pitch, ±5¢ and ±50¢ hit rates 0.5 pp. |
| IDMT, per stage and shift | Valid pair and ±1¢ hit rates 1 pp each; MAE 0.1¢. |

Methodological references: [SAINT’s RMS, misses and false-positive accounting](https://github.com/saintmatthieu/guitar-tuner/blob/b20a32891ffe0f24486aa805eb07ff32f09ce051/README.md) and [Squatch’s known-truth synthesis and +7-cent DI test](https://github.com/Squatch-Stack/squatch-tuner/blob/f8260d3a2169ffb72a7dfdc557b98e4f0bd78014/RESULTS.md). We use different recordings, windows, detectors and protocols; this is not a head-to-head comparison.
