# Source and benchmark ledger

Each row refers to the tested source, not a branch name that can move. This ledger covers the versions and experiments in this DSP evaluation. A development sample, a held-out replay and a historical baseline are separate records. A missing comparison means it was not measured on that revision, not that it passed.

| Tested source | Status or role | Preserved evidence |
| --- | --- | --- |
| `255e1a26846f16a5e9cfaf150d92c0ed575e432e` | 25 September development baseline | [Historical precision comparison](baseline-v0.9.0/paired-historical-calibration.json), [MDB](baseline-v0.9.0/paired-historical-mdb.json), [IDMT](baseline-v0.9.0/paired-historical-idmt.json), [legacy chord replay](baseline-september/) |
| `9a1c23bdf94ab4940780dded6a8f77a468053c66` | Released v0.9.0 baseline | [Reproduced real-recording baselines](baseline-v0.9.0/) |
| `306a2dee32ea400c98b85abb49365ab4a36d41f7` | Main branch starting point; same shipped DSP as v0.9.0 | [Portable baseline checks](development/portable-baseline.txt) |
| `5d60b311405fb83a5865d45388c6150bdadd47d9` → integration `e8915f93b88ab7e10cb743ab7b2b96cd95a67e6f` | Octave guard v1, superseded after downward-slip regression | [Acoustic](development/octave-v1-acoustic.json), [bass](development/octave-v1-bass.json) |
| `57e458321ac09b595a6c044c17568d2dcc1900b9` → `986828b56c356420471cc99383f45cb1c6cdcff8` | Narrower octave guard v2 | [Acoustic](development/octave-v2-acoustic.json), [IDMT](development/octave-v2-idmt.json) |
| `f814ed63436d122013ae1f2c2f74173fd6ffa85c` → `6a23d5b083ea8399a634144dc3d89d0583e8dc49` | Chroma spectral front end | [Players 00–03 development results](development/chroma-dev.json) |
| `5297d47f593f24ead57d7973c00fdf806fef46d2` → `0b90cbb1970b6d95e924dc097c338713ce0a4857` | Stiff-string refinement; integration includes both pitch changes | [Refinement alone](development/fine-pitch-calibration.json), [combined calibration](development/combined-pitch-calibration.json), [combined acoustic](development/combined-pitch-acoustic.json), [combined continuous bass](integrated-raw/mdb.json) |
| `141f2abe06faa2b90b5f99afa4482ddcdba73969` → `925b4c7b0b33aec7c58617fe2bf2a5611d62b8ab` | Live-card temporal tie-breaker | [Development result](development/temporal-dev.json), [integrated raw vs card](integrated-raw/temporal-delta.json) |
| `6785e46c524018b6f2ca42b0fce244a0c234a021` → `12e4700434aaab372d80c3aa78f706e9f3b85bee` | Independent-note guard | [Development ablation](development/chord-quality.md) |
| `c69f36b14f25d6313a371e9f1320439d1ff0ec18` → `67e5764d7eafa2345a2bcfb7bb4411fffed629d7` | Weak defining-tone and confidence scoring; frozen combined DSP | [Candidate raw](integrated-raw/), [candidate display](integrated-display/), [portable checks](portable-verification.txt) |
| `eafef3d963dacf336c6e979de45d68d01c43ff85` → `f62dff2aa8bd2b7962b1621bfa15f15dc5ea6fa8` | Test-only guard fixtures, no new DSP | 204 stand-alone checks |
| `6ced495673af40b9bc62b0ea0405fa2716fae1ef`, `952b07faba1f2c2012a46a77de1b0634e262bdc6`, `2963a79591170ee583676371e2295ba718e44e65` | Paired shift scorer, initial evidence, then full sweep; no DSP changes | [Paired shift report](PAIRED-SHIFT.md) |
| `fae2043848955451426fecb843169368975033a5` → `8762290e7af960faca38bfe947f65e2767719a92` | Independent numerical benchmark runner, no DSP change | [Runner guide](../../Scripts/benchmarks/dsp-validation/), [development gate results](development/runner/) |

The [source bundle](development/source-commits.bundle) holds the exact original development commits and integrated history through `8762290`, including rejected variants and unmodified commit IDs. Bundle refs are local archive names, not product release tags. To verify and inspect in a clone containing `306a2de`:

```sh
bundle=reports/dsp-candidate-2026-12-13/development/source-commits.bundle
git bundle verify "$bundle"
git bundle list-heads "$bundle"
# Optional: import archive refs into a separate local namespace
git fetch "$bundle" 'refs/tags/bench-20261213/*:refs/archive/bench-20261213/*'
```

A benchmark run should use a fresh output directory and a run manifest with the exact source SHAs, corpus versions and conditions. Do not replace historical results with reruns at a new commit. Whole-recording scores and development ablations have their own denominators; the archive does not average them together.

## Refinement pass

| Source | Evidence |
| --- | --- |
| `c9c26342fa47c0069ecddfe41a149bd57a007a48` → `63f6c083ca574918fa54526869a78131e56941cd` | [Chord precision acceptance, raw and card](refinement/README.md#chords-fewer-wrong-names-more-abstention) |
| `606e742405cc350c8c36c61cae17e41c552f01c4` → `a56875e3f9d044e2008c5c93972a24f315bb29e3` | Test-only additions; 264 standalone chord checks |
| `de55d364f1af3a5fbed2a2e9a5d3c3c37e189e9a` → `86d0b33b3e0a5ee5cf34a5907716a95d14114d01` | [Pitch tail guard and integrated ±7¢ retest](refinement/pitch/) |

Import the first source bundle before verifying the [refinement source bundle](refinement/source-commits.bundle), which depends on `67e5764`. No first-pass results were overwritten.
