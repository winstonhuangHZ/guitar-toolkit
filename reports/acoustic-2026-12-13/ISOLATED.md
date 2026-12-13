# Isolated acoustic notes and chords

**Revision under test:** `9a1c23bdf94ab4940780dded6a8f77a468053c66` (Guitar Toolkit v0.9.0). These are file replays of actual acoustic guitars, not synthetic fixtures. The replay uses the microphone profile and shares the production detector, tracker, evaluator, chroma, and chord code. It bypasses Apple input EQ, mic capture and the UI; on Linux it uses the audit-only FFT shim, not Accelerate. No levels were normalised or audio resampled. These numbers measure the tested path, not end-to-end Mac/iPhone accuracy.

## Tuner: Guitar Single-Note Recordings

We used all 234 acoustic recordings in [Guitar Single-Note Recordings](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes), including the author's acoustic test split (78 `deb` clips) and the two acoustic recording sources inside the author's training split (`eqm` and `eqm2`, 78 each). These are two players and three recording sources; no calibration or model fitting was done. The corpus documents WAV parameters but not the capture chain for each take. Electric recordings were excluded. There are 13 frets per string, six strings, and 37 nominal chromatic pitches (E2–E5). The app's Standard mode was separately replayed on the 18 open-string recordings.

The start marker is the first 10-ms block at or above 10% of the clip's peak block RMS. This simple rule can mark handling noise before a clean pluck; the two windows are relative to the marker, not hand-annotated note onset. Scoring uses frames ending in 150–750 ms and 750–1,500 ms; unvoiced frames are failures and a held estimate is scored if displayed. A frequency counts if it is within −50 to <50 cents of the filename's equal-tempered MIDI pitch (A4 = 440 Hz). The dataset does **not** supply measured per-frame frequency: these are nominal-note results, not a cents-precision calibration.

| Mode / subset | Recordings | 150–750 ms | 750–1,500 ms |
| --- | ---: | ---: | ---: |
| Chromatic, all acoustic | 234 | 2,013/2,804 (71.8%) | 2,744/3,510 (78.2%) |
| Chromatic, `deb` (publisher test split) | 78 | 501/935 (53.6%) | 942/1,170 (80.5%) |
| Chromatic, `eqm` | 78 | 858/936 (91.7%) | 1,111/1,170 (95.0%) |
| Chromatic, `eqm2` | 78 | 654/933 (70.1%) | 691/1,170 (59.1%) |
| Standard, open strings, frequency only | 18 | 112/216 (51.9%) | 207/270 (76.7%) |
| Standard, correct target and displayed cents within ±50 | same 18 | 129/216 (59.7%) | 218/270 (80.7%) |

The held/stabilised estimate improved aggregate chromatic scores over raw estimates (69.8% early and 74.2% late), but did not solve octave errors. There were 164 early and 375 late chromatic frames near a single octave error (1,150 to <1,250 cents absolute deviation). By physical string, high E was hardest in both chromatic windows (58.1% early, 64.8% late); grouping by string is not a claim that the app recognises the physical string. The strongest concern is inconsistency on open strings: Standard showed the right target within ±50 cents in just 3/72 early frames on `deb`. The low-score windows include pre-note noise from clips such as `deb_sA_f0.wav`: the replay held a ~166.6 Hz estimate early, then correctly tracked the A2 pluck in the later window. Do not interpret this as the clean pluck itself being misidentified for the whole period. A contrasting harmonic witness is `eqm_sE_f0.wav`, where the replay settled near 164.6 Hz at 250 ms with E2 displayed at −2.0 cents because Standard mode correctly folded the dominant second harmonic.

### Alignment sensitivity

Re-running the same recordings with **30%** of peak block RMS (a less sensitive, still automatic marker) changed chromatic accuracy to 2,500/2,805 (89.1%) early and 2,603/3,510 (74.2%) late. Standard target plus displayed cents was 186/216 (86.1%) early and 224/270 (83.0%) late. The biggest early change was on `deb`; the stricter marker moved many windows past background noise. This is not a detector setting or improvement. It shows that a single early-window percentage is not a reliable latency claim for this dataset. The isolated chord result barely moved (55/80 exact frames, 6/8 majority), and the harmonic confusions remain actionable.

## Chords: Guitar Audio Dataset for AI (GADA)

Eight [publisher demo recordings](https://gingerpianist.github.io/GADA_demo_page/) cover Am, C, Dm and F on a T. Burton J-0 BS and a Vintage V300VSB, captured with a condenser mic at 48 kHz. This is a small, selected demonstration subset, not the full GADA corpus. Using the same RMS alignment rule, we scored exact root and quality from 250–1,250 ms after the marker. Every analysed frame counts, even if unlabelled by the detector. A clip passes the descriptive majority measure only if strictly more than half of those frames are correct.

| Guitar | Am | C | Dm | F | All frames |
| --- | ---: | ---: | ---: | ---: | ---: |
| T. Burton J-0 BS | 4/10 | 8/10 | 10/10 | 6/10 | 28/40 |
| Vintage V300VSB | 9/10 | 6/10 | 9/10 | 3/9 | 27/39 |
| All | 13/20 | 14/20 | 19/20 | 9/19 | **55/79 (69.6%)** |

A label was returned on all 79 frames; 6/8 clips were correct on a majority of their frames. The two majority misses retained the right root but often lost the third: T. Burton Am returned A power on 5/10 frames, and Vintage F returned F power on 6/9. This matters for practice feedback even on clean recorded strums. It does not justify globally lowering the confidence threshold: doing so may increase confident false labels and must be tested against independent chord and no-chord audio.

## Reproduce

Use the shared replay executable described in [the main report](README.md). The supporting scripts are in [Scripts/benchmarks/acoustic](../../Scripts/benchmarks/acoustic/). Python 3 with NumPy and PyArrow, and FFmpeg on PATH are needed. Download upstream data locally (the file hashes and exact GADA paths are in [sources.tsv](sources.tsv)). No dataset audio is included here.

1. Fetch the [test Parquet](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes/resolve/a33a26243e88e7ccd4893bee30eac3219ec8bef8/data/test-00000-of-00001.parquet) and [train Parquet](https://huggingface.co/datasets/collegefishiesd/guitar-fretboard-notes/resolve/a33a26243e88e7ccd4893bee30eac3219ec8bef8/data/train-00000-of-00001.parquet) as `fretboard-test.parquet` and `fretboard-train.parquet`. The result uses only rows labelled acoustic. Verify SHA-256 against the manifest.
2. Fetch the eight WAV paths in the manifest from `https://gingerpianist.github.io/GADA_demo_page/` into a separate directory with their original filenames. These were the assets of the publisher's demo at repository revision `1bb81ffcd449226dac93b8516bbda162738dd91b`. Verify the WAV SHA-256.
3. Run `python3 supplement.py /path/to/replay results.json --fretboard fretboard-test.parquet fretboard-train.parquet --gada /path/to/gada-wavs` and then `python3 summarize-isolated.py .` to regenerate the two CSVs and print aggregate counts. Run the same scoring command with output `sensitivity.json` and `--onset-fraction 0.30` for the sensitivity check.

Files: [isolated-pitch.csv](isolated-pitch.csv), [isolated-chords.csv](isolated-chords.csv). Credit: collegefishiesd, *Guitar Single-Note Recordings*, CC BY-SA 4.0; Monika Zarudzka, Cyprian Zasada, Piotr Krzyżanowski, Klaudiusz Muszyński, Maciej Trocha and Szymon Zaporowski, *Guitar Audio Dataset for AI* (Gdańsk University of Technology), labelled demo clips. The benchmark does not claim an audio redistribution licence for the GADA demo assets. The published artifacts are scoring code and derived statistics, not source recordings.
