# Guitar Toolkit | Offline review probes

These are **reproducers**, not an app build or a claim that a particular microphone fails. The reviewed source is the Git commit `8029a10c2b23fdbc11f3f75ec607dadf286897f9`. The default is pinned even when your checkout is on another branch. It does not read local app edits.

## Run

Use a trusted clone containing that commit and its source blobs. Requirements: Git, Python 3.10+, Swift 6 with Foundation, and lld on Linux. Tested with Swift 6.0.3 on x86-64 Linux and mido 1.3.3. The macOS path is provided but has not been exercised. The runner does not install packages, open either app, start capture or download an audio corpus. For MIDI, install `mido==1.3.3` in a separate Python environment; omit MIDI with `--skip-midi`.

From the repository root:

```sh
python3 Scripts/review-probes/audit.py . --existing
python3 Scripts/review-probes/audit.py . --strict
```

From an extracted bundle, use `python3 audit.py /path/to/trusted/clone --existing` in this directory. To check a compatible **committed** fix instead, pass `--commit` followed by its full 40-character SHA. This runs code from that commit, so use trusted revisions only. To test HEAD, for example:

```sh
python3 Scripts/review-probes/audit.py . --commit "$(git rev-parse HEAD)" --strict
```

The runner reads Git objects, builds a temporary testable module using unmodified Kit sources and cleans its scratch directory. `--existing` also uses a temporary test entry point that explicitly excludes `SpectrumChecks` and `ChordChecks`; these rely on native FFT support. It does not alter the real test target. No audio device or SwiftUI view is under test. Running against the older main commit will not work because some candidate APIs do not exist there.

## Reading results

- Default: print diagnostics and a count of counterexamples. Exit 0 means the experiment completed, **not** that the reviewed code is correct.
- `--strict`: exit 1 when any proposed invariant is violated. The reviewed build produced **9** counterexamples with MIDI, **8** without. Build/runtime errors can also exit nonzero: verify that the summary was printed. A zero count on a future revision is not a substitute for native tests.
- `--existing`: in the reviewed build **11,145 assertions passed** in the portable subset. These are assertions, not 11,145 independent field trials. Existing test failures abort the runner.
- `ReviewProbes.swift`: one-block stall (real timer, six reads or 1.5 s timeout), held pitch, cold-start chroma, detector shortcut, progression consistency and silence denominator. Startup introspection intentionally fails if the stored analyser changes. The observer's `fresh` label means raw pitch present and not marked held. It does not itself establish real freshness.
- `PitchAndCatalog.swift`: seeded G3 then noisy B3 vs cold acquisition, catalogue enumeration, root-only power shapes, template tuning and hint-only completion. Small floating-point differences are expected between platforms. The retention search identifies different admission criteria; it does not adjudicate the new note.
- `Reattack.swift`: gate only. E/C/D/Am, 48 kHz, 4,096-sample DC-removed RMS, ten phases per chord, 100 ms steps. Half-scale each primary waveform and add a delayed, scaled copy. Count first gate opening by 400 ms after nominal re-strike. The zero-gain case is a decay-only control. This matrix is diagnostic; it is not one of the nine strict assertions.
- `TempoMap.py`: in-memory 90/120/150/180 BPM MIDI controls, four beats at tick zero. Compares expected duration, mido and the repository parser.

Nine strict checks cover fresh evidence, held median, startup chroma, conflicting grades, no-signal treatment, tentative shortcut, low-clarity switching, power fifths and MIDI timing. These are review hypotheses or proposed acceptance criteria, not all equally severe defects. Displayed catalogue, hunt, profile and repeat-strum metrics are additional evidence. No result validates native AVFoundation, Accelerate, GUI scheduling, app signing, routing or room acoustics.

## Repaired-revision diagnostics

See [the remediation ledger](../../docs/ENGINEERING_REMEDIATION_2026-12-13.md) for comparisons and limitations.
On repaired revisions the runner additionally exercises reference-window suppression and narrow click masking,
the active-tuning template resolver and separately credited Hunt answers. The **REARM** rows retain the original
production RMS gate protocol. **SHADOW** rows use a separate 10 ms hop experiment on same, nested and adjacent
synthetic strums. They describe detected events, not credited answers, and are not a production threshold target.
Use the full committed SHA as shown above. Archived revisions retain their original diagnostic API.
