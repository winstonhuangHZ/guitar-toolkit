# Web chord recognition experiment

This work compares local browser detectors for isolated guitar strums. It is
separate from the tuner and from the sequential chord-shape check, which
evaluates one expected pitch at a time. The native Swift DSP and previously
published native benchmark numbers do not describe this implementation.

## Candidate contract

Both candidates expose a per-sample-rate detector accepting 8,192 mono PCM
samples. A result consists of a pitch class (`C = 0`, through `B = 11`), a key
from the chord quality catalogue, and a unitless confidence score. An
uncertain frame has no label. Confidence is a ranking signal (not a calibrated
probability or a statement about the player's accuracy).

The display has its own temporal stabilisation and input lifecycle. Starting
the finder must not leave string checking active. Stop, route changes,
denied permissions, late permission resolution, and the loss of a stable
signal must clear capture and/or the displayed chord as appropriate. All
processing stays on device.

## Decision rule

Compare frozen candidates on identical samples using
[the browser benchmark](../Platforms/Web/tests/chord-recognition-benchmark.md).
Count withheld guesses in the denominator for exact root and quality. Check
single notes, silence/noise, and major/minor/power confusions separately.
Use recorded acceptance examples as a separate check from synthetic
development fixtures. Time measurements from desktop Node do not establish
phone performance.

Keep the release site unchanged until a candidate has passed these checks
and its integrated microphone and UI workflows have been tested. A reproducible
experiment or candidate branch is not a claim of native-level parity.

## Candidate selected · 14 December 2026

The **harmonic-spectrum** candidate stayed with the correct major/minor quality
on 33/36 weak-third synthetic examples versus 15/36 for the template candidate.
It also had a strict majority on 7/8 GADA acoustic strums versus 5/8. Neither
labelled any of the 120 synthetic single-note or noise controls. The template
candidate scored better across all reserved synthetic qualities, so this is
a selection for the stated acoustic and weak-third goals, not a universal win.
The GADA examples are eight isolated strums from two guitars.

The independently scored raw results (no audio) are in
[`reports/web-chord-recognition`](../reports/web-chord-recognition/).
The selected implementation is used without threshold changes. User-facing
label hold/clear is checked separately:

```sh
cd Platforms/Web
npm test
python3 tests/chord-browser-smoke.py
```

The browser smoke fixture sends a synthesised C, silence, then Dm through
Chromium's virtual microphone, exercises the real detector, and checks the mic
track has ended on route change. It does not certify Safari, a physical
device, room noise, or user playing technique.
