# Acoustic tuner: six-approach evaluation

**Decision: research only.** Do not merge the prototypes as a bundle or tag v0.10.1 from this comparison. The integration candidate, not the shipped v0.10.0, is the paired baseline. The existing [v0.10.0 comparison](../acoustic-octaves-v0.10.1/README.md) remains separate.

## Reserved GuitarSet players 04–05

60 real mono acoustic guitar clips, 10,096 eligible annotated frames and 1,983 note events; player 04 and 05 results are disaggregated in the archive. The DSP stays frozen for each row. Agents used 00–03 for development; 04–05 had appeared as aggregate numbers during earlier rounds and are not a fresh external or untouched test. A fresh reading within 50 cents of +1200 or −1200 cents is a near-octave error. “Lost correct” means previously fresh and within ±50 cents, then wrong or not fresh. Held/blank outputs never count as correct. Frames within a note are correlated: events and transitions are reported rather than treating 10,096 frames as independent observations.

| Variant | Exact revision prefix | Octave frames | Events with octave errors | New octave frames | Lost correct | Fresh | Within ±5¢ | Within ±50¢ |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Integration candidate | `e01d087` | 104 | 39 | 0 | 0 | 9677 | 5101 | 8930 |
| Multi-candidate NSDF | `cf90db3` | 83 | 34 | 1 | 3 | 9690 | 5118 | 8969 |
| Harmonic consistency | `52d0aa8` | 88 | 31 | 1 | 0 | 9677 | 5109 | 8947 |
| Subharmonic rejection | `fc275cf` | 82 | 34 | 1 | 2 | 9684 | 5116 | 8957 |
| Multi-source v1 (rejected) | `cbe3492` | 72 | 26 | 0 | 0 | 9677 | 5116 | 8962 |
| Multi-source revised | `94a5041` | 81 | 31 | 0 | 0 | 9677 | 5115 | 8953 |
| Onset-aware tracking | `ce27a85` | 104 | 39 | 0 | 3 | 9677 | 5135 | 8991 |
| Multi-resolution | `7fd8401` | 79 | 29 | 0 | 1 | 9679 | 5107 | 8956 |

The original multi-source scorer had the largest gains on this split but failed the matched weak-fundamental control: 480/480 previously correct frames became wrong. The revised scorer kept all 480 and recovered 480/480 upper-note+bleed frames on those development controls, not a blind test. Its true GuitarSet gains above are not an abstention artefact; freshness is unchanged. The substitution is applied after tracking and does not update lower-level history, making hold/reacquisition handoff a specific remaining risk. In an isolated Linux run on 3,568 development frames its process CPU including CSV rose from 2.06 to 2.30 ms/frame; this is not device latency. The first scorer is ruled out, regardless of GuitarSet rank.

The onset variant is a separate latency/nearby-note improvement, not an octave-error solution. It cut median acquisition from 120 to 70 ms for the controlled one-fret probes, but lost three previously correct reserved frames. The octave-specific methods overlap on real events; their gains cannot be added. Multi-resolution changed no true octave-switch outcome in its small development sample (3/4 both). The subharmonic experiment did not improve a separate weak-fundamental bend/vibrato stress grid.

The three candidates harmonic, revised multi-source and multi-resolution recovered 42 different development frames in total (22/24/31 individually). This is the union of isolated corrections, not the result of combining their algorithms.

## Independent AG-PT-set pilot

[AG-PT-set](https://zenodo.org/records/10159492) was independently recorded. The 19 takes were chosen deterministically from metadata (one hash-selected take for each of six player/instrument groups × two pluck styles, and seven groups' percussive takes). Member ZIP CRC and published SHA-256 were verified. See the pilot script and manifest. Register is scored against MIDI note labels, not a calibrated reference frequency. Captures score fresh frames 100–250 ms after each annotated onset, capped 60 ms before the next. “Unpitched fresh” means the tuner reports a note following an annotated percussive hit, irrespective of whether the guitar body has resonances. No source audio is redistributed.

| Variant | Pitched readings with right note (of 2,142) | Octave errors | Fresh readings on percussion (of 300) |
| --- | ---: | ---: | ---: |
| Integration candidate | 2137 | 0 | 83 |
| Multi-candidate NSDF | 2137 | 0 | 83 |
| Harmonic consistency | 2137 | 0 | 83 |
| Subharmonic rejection | 2137 | 0 | 83 |
| Multi-source v1 (rejected) | 2137 | 0 | 83 |
| Multi-source revised | 2137 | 0 | 83 |
| Onset-aware tracking | 2141 | 0 | 83 |
| Multi-resolution | 2137 | 0 | 83 |

The pilot is a **regression check**, not proof the octave gain transfers: its baseline had zero octave errors. The 83 readings spanned 49 of 100 scored percussive hits. The percussion counts expose an existing false-positive problem. None solved it. The matched 72-case shared synthetic probe was also identical for all variants: 384/384 within ±5¢ for clean signals, and only 404/768 within ±50¢ of the designated primary with competing notes. A mix does not necessarily have one correct tuner answer. Percussion false positives and weak fundamentals require explicit negative controls, not greater confidence in noisy corrections.

Recommendation: advance multi-resolution and revised multi-source separately to a fresh stress test. Multi-resolution removed 25 octave frames across a net 10 affected events, with one prior correct reading lost; revised multi-source removed 23 across a net eight events without losing any prior correct reading on this split. Neither is cleared for release.

## Release gates

1. Do not keep tuning thresholds on GuitarSet players 04–05. Freeze a shortlist before collecting a genuinely unseen corpus with actual baseline octave failures. Include multiple guitars/people, natural harmonics, deliberate octave transitions, capo/altered tunings, low bass, heavily overlapping strings, real rooms, and unpitched/background controls.
2. Require fewer octave errors at both frame and note-event level without substituting other wrong notes, holds or blanks. Report previous-correct→wrong separately; inspect the hardest notes and hold transitions. Add per-instrument note-event rates and paired uncertainty before selecting on small gains.
3. Verify Mac/iPhone microphone transitions, raw/stable/display agreement, false positives after percussive hits and realtime CPU before release. Do not change chord recognition or advertise cent accuracy from nominal AG-PT-set labels.

## Reproduce

The [study archive](acoustic-six-way-study.tar.xz) includes the frozen Git bundle, SHA ledgers, evaluators, paired frames, external selection manifest, matched controls and results. Verify the bundle in a clone containing this report's parent and v0.10.0. Fetch its experiment refs with `git fetch ./experiments.bundle 'refs/heads/acoustic-six/*:refs/heads/acoustic-six/*'` inside the extracted archive directory. Rebuild each revision with Swift 6.0.3 on Linux from `Scripts/benchmarks/precision/build-precision.sh CHECKOUT OUTPUT v0.9.0` (the final argument selects the modern replay entry point, not the evaluated revision). For the common runner put the candidate's `Scripts/benchmarks/acoustic` on `PYTHONPATH`, provide GuitarSet's `annotation.zip` and `audio_mono-mic.zip` together in the dataset directory, and run `python common.py BINARY DATASET OUT --baseline baseline` after omitting `--baseline` on the reference run. For the external pilot use `python agpt.py --retrieve` then `python agpt.py --replay BINARY OUT.csv`; select a separate data directory or remove large sparse intermediates after replay. Dependencies: Python 3, NumPy and curl. CPU from the common replay is exploratory and affected by concurrent jobs. Native end-to-end validation is not claimed.
