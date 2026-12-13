# Acoustic octave finalists: second evaluation

**Recommendation: advance revised multi-source (`94a5041`) to native validation. Do not ship either prototype yet.** Multi-resolution's loss of previously correct weak-fundamental readings changes the recommendation from the [first comparison](../acoustic-six-way/README.md). All binaries and threshold settings were frozen before the fresh recordings/stimuli were scored. The baseline was the unreleased integration candidate `e01d087`, not v0.10.0. See [protocol](PROTOCOL.md) and the [replay artifact](acoustic-finalist-evidence.tar.xz).

## Recorded notes and register changes

| Metric | Integration candidate | Multi-resolution `7fd8401` | Revised multi-source `94a5041` |
| --- | ---: | ---: | ---: |
| Isolated Fretboard acoustic octave frames / 2,574 | 77 | 70 | **66** |
| Upward register-change octave frames / 594 | 132 | **131** | 132 |
| Downward register-change octave frames / 594 | 47 | 47 | **44** |
| Previously correct frames lost in the above scored windows | — | 0 | 0 |
| Fresh readings across all three scored windows | 3,068 | 3,068 | 3,068 |
| Palm-mute octave frames / 2,456 | 5 | 5 | 5 |
| Corroborated natural-harmonic octave frames / 666 | 0 | 0 | 0 |

- [Guitar Fretboard Notes](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes) contributed 234 acoustic singles across three source groups. The 108 octave transitions were **made from real recorded plucks**, not recorded human transitions. Three of the revised scorer’s 14 corrected frames came from the same note pairing repeated at three overlap levels. This is an improvement on these recordings, not 14 independent repairs. No existing acquired switch was slower on paired comparison. Multi-resolution acquired one extra upward case late (450 ms); four later post-acquisition frames in that case were again at the wrong octave. That extra case, not a delay on previously acquired switches, changed the upward median from 175 to 200 ms.
- [AG-PT-set](https://zenodo.org/records/10159492): 28 untouched-by-these-variants takes from the earlier external corpus (all different takes from the initial pilot), selected by filename hash across seven player/instrument groups. The 2,456 palm-mute frames are from 840 note events; the five errors were on four events and neither fix solved them. The 666 natural-harmonic frames are from 222 spectrally corroborated hits and are a limited regression check. Analysis reads the annotation's nominal touched position separately from its sounding register. The data are not calibrated for cent accuracy.

## Weak fundamentals and false octave flips

| Paired stress condition | Baseline denominator | Multi-resolution | Revised multi-source |
| --- | ---: | ---: | ---: |
| Original weak-low controls: formerly correct → wrong | 480 previously correct | 367 | **0** |
| Fresh weak-low controls: formerly correct → octave error | 229 previously correct | 167 | **14** |
| Fresh upper with bleed: octave error → correct | 203 baseline octave frames | 173 | **203** |
| Fresh ordinary lower: formerly correct → wrong | 432 previously correct | 0 | 0 |

The first weak-low grid was used in multi-source development, so its 0/480 does not predict performance on unseen conditions. The second used continuous detuning, random phases and decay, and independently varied weak-odd amplitude. All 14 newly false octave readings for revised multi-source came from three of those new synthetic notes. This benchmark is designed to create difficult cases, not estimate how often false positives occur in practice. Annotated percussion still produced 83/300 fresh pitches in the first external pilot for all finalists; this round does not change or solve that. The revised scorer also applies its correction after the tracker, so the tracker can still show an older register on a subsequent hold even though paired Fretboard tests did not see a new such reversal.

In the same interleaved Linux replay, process cost (including CSV) was **1.762 → 1.706 ms/frame** for multi-resolution and **1.762 → 1.942 ms/frame** for revised multi-source. Don’t interpret this as a measurable app latency difference; plan for roughly 10% more replay CPU on this sample for revised multi-source and verify input-thread and device conditions. No macOS/iOS microphone release test has run on either finalist.

## Next gate

Keep revised multi-source as the sole carry-forward experiment. Isolate the weak-fundamental veto and held-output transition using the newly failing cases as *development* fixtures. Freeze any subsequent correction before checking another untouched stress distribution and device captures (ordinary low strings, weak and moving fundamentals, deliberate octave changes, and unpitched taps). Require fewer new wrong readings without enough latency or coverage loss to negate the gains. The new evaluation is reports-only: no shipping DSP or releases were changed.

## Reproduce

The [first comparison archive](../acoustic-six-way/acoustic-six-way-study.tar.xz) contains the exact experiment commits in a Git bundle, the CLI build guide and shared scripts. Use the modern precision CLI replay and its Git revisions unchanged. Run `agpt.py --retrieve` from that prior archive first to populate the metadata and sparse audio container; place it beside this report generated directory as `acoustic-6way`, or set the equivalent module search path. Then:
1. Install Python 3, NumPy and PyArrow; add the old archive and the repo’s `Scripts/benchmarks/acoustic` to `PYTHONPATH`. In this archive run `python hard.py --fetch`, then `python hard.py --replay BINARY OUT` and `python hard.py --compare BASE_OUT OUT`.
2. Download the train/test Parquet files from [the frozen Fretboard dataset revision](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes/tree/a33a26243e88e7ccd4893bee30eac3219ec8bef8/data), named locally `fretboard-train.parquet` and `fretboard-test.parquet`. Check `fretboard.sha256`, run `python real_switches.py BINARY DATASET_DIR OUT`, then `python pair_switches.py` with `base`, `multires` and `multisource` output directories beside the script.
3. Run `python weak_blind.py BASE_BIN MULTIRES_BIN MULTISOURCE_BIN OUT`, or `python original_weak.py BASE_BIN CANDIDATE_BIN` for the prior control grid. With the current real notes in place, run `python cost.py BASE_BIN MULTIRES_BIN MULTISOURCE_BIN` serially. The artifact contains per-frame transitions, CPU measurements and corpus hashes; no source audio is redistributed.
