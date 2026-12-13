# Acoustic-guitar detector benchmark · Guitar Toolkit v0.9.0

**Tested revision:** [`9a1c23b`](https://github.com/winstonhuangHZ/guitar_tuner/commit/9a1c23bdf94ab4940780dded6a8f77a468053c66), the published v0.9.0 beta. **13 December 2026.** GPT-6.3 Astra ran the GuitarSet benchmark; the isolated-note and strum tests are independent checks on the same detector code.

**Follow-up:** [Tuner precision and September comparison](precision/README.md) measures frequency errors against a known reference, rather than scoring the note name alone. The original acoustic and chord results below are unchanged.

**Verdict:** The tuner usually found the right note in sustained single-note passages but was less reliable at tuning-grade precision and around the start of isolated plucks. The chord detector was useful as a hint on isolated strums, but did not reliably identify chords in continuous acoustic playing. Those are different tests, not conflicting estimates of one accuracy number.

| Evaluation (real recorded audio) | Main result |
| --- | --- |
| [GuitarSet 1.1.0](GUITARSET.md), 180 solo excerpts, sustained monophonic frames | Fresh pitch within 50 cents: **23,772/27,108 (87.7%)**; within 5 cents: **12,552/27,108 (46.3%)**. Median absolute difference **5.35 cents**, conditional on a fresh reading. |
| [GuitarSet 1.1.0](GUITARSET.md), 177 accompaniment excerpts, supported performed labels | Exact root and quality: **5,748/36,577 (15.7%)** of eligible frames; **37.5%** of emitted names. Exact on frames with the full reference major/minor triad sounding at the centre of the analysis window: **3,327/10,918 (30.5%)**. |
| [Guitar Single-Note Recordings](ISOLATED.md), 234 acoustic clips from two players | **71.8%** early and **78.2%** late within 50 cents of nominal chromatic pitch. The alternative alignment changes these to **89.1%** early and **74.2%** late; do not interpret this dataset's early score as lock latency. |
| [GADA demo](ISOLATED.md), eight isolated strums, two acoustic guitar models | Exact root and quality **55/79 (69.6%)** of frames; correct on a majority of frames in **6/8** clips. This is a small check, not a general accuracy estimate. |

## What to fix and verify next

1. **Preserve thirds and handle uncertain labels.** A same-root power chord accounted for 4,306 of the 9,594 wrong emitted names in GuitarSet; it also dominated both GADA clip misses. Check voicing and chroma evidence before adjusting confidence limits. Keep open-chord and no-chord audio as regression controls so a change cannot improve recall by calling everything a chord.
2. **Investigate octave errors and delayed acquisition separately.** Compare wrong-octave estimates, short held reads from handling noise, and truly quiet plucks, across low E, B, and high E. Keep raw frequency and final target distinct: harmonic folding sometimes recovers the correct open string even when the frequency estimator is one octave high.
3. **Replay the same WAVs through the native macOS benchmark, then test physical input.** Compare Linux core results with Apple Accelerate and input EQ before blaming individual components. Run Intel/Apple Silicon Mac and iPhone tests on quiet and ringing acoustic strings, repeated attacks, background noise, and back-to-back chord changes. Check what the UI actually displays in addition to offline predictions.

## Scope and reproducibility

These results are for headless, pre-input-EQ audio replay. They do not prove what a particular Mac/iPhone microphone, room, AVAudioEngine route, recording level, or UI will do. The portable probe calls the app's DSP types at the normal analysis cadence. On Linux only, the build script substitutes a temporary Hann-windowed FFT implementation for the unavailable Accelerate path; it validates FFT magnitudes separately, not equivalence of the entire Apple app. No shipping source or defaults were changed. Counts use adjacent overlapped frames; they are descriptive, not independent trials. No dataset was used to change parameters.

With Swift 6 and Python 3, run from a checkout containing this report:

```sh
bash Scripts/benchmarks/acoustic/build.sh "$PWD" /tmp/guitar-acoustic-replay
python3 Scripts/benchmarks/acoustic/acoustic.py /tmp/guitar-acoustic-replay /path/to/guitarset-zips > guitarset.json
```

On Linux the build needs `lld`, and the scorers need NumPy (plus PyArrow and FFmpeg for the isolated clips). The two detailed reports list fixed sources, hashes, coverage, metric denominators, and commands. The repository includes results and scoring code, not dataset audio.

For follow-up on macOS, the existing `swift run -c release GuitarTunerBenchmark INPUT.wav OUTPUT.csv microphone chromatic` exercises the app's Apple offline EQ path. That follow-up was not run for this report.
