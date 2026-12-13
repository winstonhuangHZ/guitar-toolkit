# Revised Multi-source: hold-after-correction replay

Freeze: reference `e01d0877d10df5bf2c4eb5e8f6fbcabaf2633883`, experiment `94a5041e28df91e87bb91e7b2e01aef270667445`. The candidate branch imports the same two changed DSP source files over the reference, verified at the Git tree level.

This is a paired portable replay, not a microphone test. The three groups have 36 generated clips each: upper note with bleed, true lower with weak odd harmonics, and ordinary lower. The test uses modest detuning, a varied cutoff and 44.1/48 kHz. The replay checks that raw frequency, RMS, gate and clarity do not change, and scores fresh and held estimates separately. Held-octave-after-correction means a held estimate about ±1200¢ from the injected reference following a corrected fresh result in the previous 200 ms. All cases are generated locally, with the same inputs for both binaries.

Run with Python 3 and NumPy:
```sh
python hold-audit.py REFERENCE_PRECISION_REPLAY CANDIDATE_PRECISION_REPLAY RESULTS_DIR
```
Build each portable replay with `Scripts/benchmarks/precision/build-precision.sh CHECKOUT BINARY v0.9.0` on Swift 6.0.3 (the selector uses the current-compatible replay API). The concrete x86-64 Linux binaries in this run had these SHA-256s:
- Reference `bb5c84caa7fd3b9c0acdfa9a751ff0ea4fda5587706d927fb3e2fc846b552152`
- Candidate `01fe98c07d3067cc223539a0aa694ba4c704c8cb9b7ffbb169973fcaa4a23746`

The [summary](hold-audit.json) and compressed frame CSV accompany this report. The candidate produced 266 fresh corrections for the upper-note group, but 44 later held octave frames across 12 clips. It introduced one fresh octave error in the weak-low group and changed no ordinary-low readings. Counts describe the fixed stress construction, not real-world failure rates. A passing build alone cannot clear this blocker.
