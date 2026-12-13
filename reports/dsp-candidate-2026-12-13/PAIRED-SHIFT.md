# Paired pitch-shift test on recorded guitar

**Baseline:** v0.9.0 (`9a1c23b`). **Candidate pitch implementation:** `0b90cbb`, unchanged in integrated DSP candidate `67e5764`. Offline microphone profile before Apple EQ.

The [Squatch benchmark](https://github.com/Squatch-Stack/squatch-tuner/blob/f8260d3a2169ffb72a7dfdc557b98e4f0bd78014/RESULTS.md) uses a known +7¢ shift on real guitar DI and checks whether the tuner recovers the *difference*. This benchmark uses that idea, not its code. The [SAINT benchmark](https://github.com/saintmatthieu/guitar-tuner/blob/b20a32891ffe0f24486aa805eb07ff32f09ce051/saint/PitchDetector/Test/README.md) reports RMS error and detection/miss behaviour; its headline ≈7¢ is RMS error, not the +7¢ shift protocol. This is not a head-to-head product comparison: captures, metric definitions, scoring windows and references differ.

## Method

Replay all 312 [IDMT-SMT-Guitar V2](https://doi.org/10.5281/zenodo.7544110) isolated electric guitar files. Resample copies using a Kaiser-windowed band-limited polyphase filter, ratios 2715:2726 and 2726:2715 (achieved shifts ±7.000037¢), then replay at original 44.1 kHz. Align the 450–1,050 ms steady analysis interval, measured from XML onset and clipped at XML offset, to the corresponding original-sample interval after resampling. Score the difference between per-clip median readings, at least four observations on either side. Stable and gauge exclude held values; the gauge also requires the expected chromatic target throughout the valid window. Report misses separately; no nominal frequency is used as the reference for the difference.

| Stage and applied shift | v0.9.0 (within 1¢ / eligible; P95 / max error) | Candidate (within 1¢ / eligible; P95 / max error) |
| --- | --- | --- |
| Stabilised, −7¢ | 311/312; 0.26¢ / 700.49¢ | **312/312; 0.25¢ / 0.49¢** |
| Stabilised, +7¢ | 312/312; 0.31¢ / 0.62¢ | **312/312; 0.30¢ / 0.65¢** |
| Gauge, −7¢ | 308/312; 0.25¢ / 0.50¢ | **312/312; 0.25¢ / 0.50¢** |
| Gauge, +7¢ | 308/312; 0.28¢ / 0.55¢ | **312/312; 0.30¢ / 0.70¢** |

The baseline's gross −7¢ failure was Ibanez `G53-50205-1111-00097`: the stabilised median jumped from 147.51 Hz to 220.18 Hz after lowering the same take by seven cents. The gross error is included in the frequency metric, not filtered out. Small-error P95 was broadly unchanged. The gain is removal of that failure and better gauge availability.

This measures **relative tracking**, not absolute cents accuracy: consistent frequency bias can cancel between versions of the same recording. The independent known-frequency calibration and note-identity metrics remain necessary.

[Summary JSON](paired-shift.json) · [Per-clip results](paired-shift.csv.gz) · [Replay script](../../Scripts/benchmarks/dsp-validation/paired-shift.py). Requires Python 3 with NumPy and SciPy, two precision replay binaries built from the named Swift revisions, and the publisher ZIP. Source audio is not included.

## Full two-direction sweep

The follow-up used the same 312 recordings and methods on **v0.9.0, September `255e1a2` and the candidate**, preserving the first ±7¢ run above. Each magnitude supplied **312 pairs per direction** for each build. The table gives absolute error in the measured shift from stabilised per-clip medians; the last column is gauge availability with the expected nominal note (out of 312 per direction). The resampler tracks each requested offset to within 0.00005¢ before scoring.

| Shift magnitude | September max −/+ | v0.9.0 max −/+ | Candidate median −/+ | Candidate P95 −/+ | Candidate max −/+ | Candidate gauge eligible −/+ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| ±0.1¢ | 700.790 / 0.625 | 700.790 / 0.625 | 0.023 / 0.022 | 0.284 / 0.320 | 0.581 / 0.636 | 312 / 312 |
| ±0.5¢ | 700.670 / 0.614 | 700.670 / 0.614 | 0.024 / 0.026 | 0.287 / 0.318 | 0.567 / 0.648 | 312 / 312 |
| ±1¢ | 700.616 / 0.623 | 700.616 / 0.623 | 0.025 / 0.029 | 0.287 / 0.317 | 0.562 / 0.639 | 312 / 312 |
| ±2¢ | 700.714 / 0.647 | 700.714 / 0.647 | 0.027 / 0.034 | 0.281 / 0.312 | 0.547 / 0.614 | 312 / 312 |
| ±5¢ | 700.962 / 700.899 | 700.962 / 700.899 | 0.037 / 0.039 | 0.252 / 0.289 | 0.558 / 0.598 | 312 / 312 |
| ±7¢ | 700.491 / 0.615 | 700.491 / 0.615 | 0.039 / 0.050 | 0.253 / 0.302 | 0.493 / 0.646 | 312 / 312 |
| ±10¢ | 700.830 / 700.670 | 700.830 / 700.670 | 0.043 / 0.047 | 0.236 / 0.280 | 0.435 / 0.559 | 312 / 312 |
| ±25¢ | 699.903 / 699.451 | 699.903 / 699.451 | 0.045 / 0.053 | 0.192 / 0.233 | 0.335 / 0.495 | 312 / 310 |

The candidate was within 1¢ on **all 4,992 stabilised pairs**. Its worst stabilised relative error was **0.65¢** across this sweep. The ±0.1¢ lane has median errors around 0.02¢ but P95 around 0.3¢: it does **not** establish reliable tenth-cent discrimination on every recorded pluck. At +25¢ the candidate gauge excluded two pairs whose displayed note did not stay on the expected nominal target, while the frequency estimate remained available. Both shipped baselines had approximately 700¢ gross outliers on a small subset; none occurred in this candidate's paired sweep.

[Full summary, all stages](paired-sweep/summary.json) · [September per-clip results](paired-sweep/september.csv.gz) · [v0.9.0 per-clip results](paired-sweep/baseline.csv.gz) · [Candidate per-clip results](paired-sweep/candidate.csv.gz). These archives are separate from the initial ±7¢ result. An append-only run is produced by specifying a new output directory.
