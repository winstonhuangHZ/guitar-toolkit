# Changelog

## v0.10.2-rc.1 · Release candidate

[Guitar Setup](docs/GUITAR_SETUP.md) adds a guided workbench for six-string guitars. Record neck relief and string height in millimetres or 64ths of an inch, save a baseline and check the change. Compare intonation by saddle, including shared pairs on three-barrel bridges. Use manual readings without microphone access, or bring in a reading from the existing tuner. No pitch or chord algorithm changes.

## v0.10.1 Beta

Revised Multi-source is the only new production algorithm from the six acoustic experiments. It checks suspected octave errors when another string is ringing, and preserves a confirmed correction as the note fades. This patch does not change chord recognition.

![GuitarSet octave errors: 126 to 104 to 81. Separate controlled decay replay: 44 wrong-octave holds to zero.](assets/benchmarks/v0.10.1-acoustic.svg)

The reserved recordings and generated decay clips are separate offline tests. Quiet notes can still be misread, and this beta has not been validated through a live microphone. [Methods and exact revisions](docs/TUNER_BENCHMARK.md#v0101-acoustic-octave-tracking).

## v0.10.0 Beta

Better chord recognition on recordings and far fewer wrong-octave readings on electric guitar. The new chord display favours a blank over a weakly supported name, and the tuner can hold the last reliable pitch for one frame when a quiet signal suggests a sudden jump to a lower harmonic.

![Exact chord recognition on September, v0.9.0 and v0.10.0](assets/benchmarks/v0.10.0-chords.svg)

![Wrong-octave rates on September, v0.9.0 and v0.10.0](assets/benchmarks/v0.10.0-octaves.svg)

| Recorded test | September `255e1a2` | v0.9.0 | v0.10.0 |
| --- | ---: | ---: | ---: |
| Acoustic accompaniment, exact chord | 20.1% | 15.7% | **40.7%** |
| Complete acoustic triads, exact chord | 35.9% | 30.5% | **75.0%** |
| Isolated electric chords, exact chord | 61.5% | 60.3% | **99.1%** |
| Sustained acoustic notes, octave errors | **270** | 295 | **270** |
| Steady electric notes, octave errors | 15 | 15 | **0** |
| Decaying electric notes, octave errors | 92 | 95 | **10** |

- The new chord detector better distinguishes weak thirds from harmonics. The display can settle a close ranking without changing practice scoring.
- The tuner recognises more true low fundamentals, corrects some bias from stretched partials and guards against brief wrong-octave locks. Octave errors still occur, particularly during decay and note changes.
- An independent [numerical benchmark runner](Scripts/benchmarks/dsp-validation/) records exact commits and compares known-frequency and recorded tests separately. The 16-offset paired sweep and the post-refinement ±7¢ retest are archived with both baselines.

The plots are offline replays of named datasets, not live microphone measurements or guarantees on unfamiliar input. [Technical report, exact counts and known limitations](docs/TUNER_BENCHMARK.md#v0100-release-comparison).

## v0.9.0 Beta

[Previous release and downloads](https://github.com/winstonhuangHZ/guitar_tuner/releases/tag/v0.9.0) · [Original acoustic and calibration reports](https://github.com/winstonhuangHZ/guitar_tuner/tree/a5194f42458f9794e46d9fe2f4c2b356710102d6/reports/acoustic-2026-12-13).
