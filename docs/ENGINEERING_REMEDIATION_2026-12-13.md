# Guitar Toolkit · engineering review follow-up

**13 December 2026 · software checks and field-test plan, not a device certification**

The [original review](ENGINEERING_REVIEW_8029a10.md) is deliberately unchanged. The reviewed candidate
was `8029a10`; the pre-repair baseline for this pass was [`337e62e`](https://github.com/winstonhuangHZ/guitar_tuner/commit/337e62eb4d75d98e4b2df3ea04b8f871673f9b10).
All **nine** counterexamples still reproduced on that baseline despite **11,149** passing checks in the portable subset.
After the repairs, **11,372** portable assertions pass and the same strict probes report **zero** counterexamples. Those are nine software invariants, not a microphone accuracy score.

## Release decision

- **Block a package** on a failing native build, callback guard, bundle or resource check, portable regression,
  or on reproducible stale-generation credit, reference-only credit or a discontinuity when entering hold.
  Check [Engineering checks](../.github/workflows/engineering-checks.yml) on the exact commit being shipped.
  CI is read-only and does not sign with a developer identity, notarise or publish a release.
- **Beta limitations:** fast or quiet re-strums can still fail to advance. A detected pitch does not identify
  a particular physical string or finger. No room, hardware, live-guitar accuracy, iOS microphone or
  end-to-end latency claim follows from CI. Keep tempo-ranked switching and microphone rhythm grading
  out of the verified feature set.
- **Before a stable audio release:** complete the paired device matrix below. Do not adopt the experimental
  onset detector, change input-channel policy or loosen the noise gate just to improve synthetic counts.

## Disposition by review section

| Finding | Change and evidence | Still to verify |
| --- | --- | --- |
| 1 · Repeated windows / late callbacks | [Capture changes](https://github.com/winstonhuangHZ/guitar_tuner/commit/4dd09a676573c0ba50fd73b6ebb258d9241dd794): generation, tap token, end sample and monotonic time travel together. Snapshots include skipped writes; consumers reject duplicates. A no-progress watchdog continues after startup. One 4,096-sample E2 write at 48 kHz yielded **1** fresh observation, **0** shape advances, Bend still acquiring. Tests cover advancing silence, wrap, dropped blocks and stale taps. Scoring receives ordered events independently of view redraws. | Device stalls, delayed rendering and scheduling under load. Frame identity is not proof of a physical onset. |
| 1 · Startup and lifecycle | Restore requested input and configure chroma before the first measurement. The bass probe now starts at **442 Hz / MIDI 23 / 32,768 samples**, not 440 / 36 / 8,192. Preserve requested input on fallback and distinguish active routing. Invalidate capture and playback on transitions. | Deny → grant, unplug, default-route fallback, sleep/wake, iOS interruptions and media resets, simultaneous windows and 44.1↔48 kHz. Input channel averaging is unchanged. |
| 2 · Hold and retention | Hold the displayed median. Four 110 Hz frames, a 120 Hz outlier and a gated frame give **110 → 110 Hz**, zero discontinuity. Relaxed tracking alone cannot admit a distant note; the seeded noisy B3 switch after G3 no longer contradicts cold admission. No global threshold increase. | Pair quiet acquisition, string switches, long tails, vibrato and real bends. The original G/B/E complaint is not a proven single-cause diagnosis. |
| 3 · Recognition vs judgement | [Shared target rules](https://github.com/winstonhuangHZ/guitar_tuner/commit/bf01932bc44c51b1d3cacc6cfc5483f3123b5ed8): no credit for the tentative C shortcut. C + F♯ against C and C against Cmaj7 are wrong, retaining diagnostic scores 0.80 and 0.75. Correct + no signal gives **1/1 judged, 1/2 covered**. Distinct live evidence, the prompt boundary and nested-target gate protect learning; guided shape checks consume ordered measurements. | Real playing across repeated, adjacent, nested and unison targets; a unified acoustic onset identifier remains experimental. |
| 3 · Output ownership / self-grading | [Output changes](https://github.com/winstonhuangHZ/guitar_tuner/commit/9833e76ca2da783dae002119c0b29bb6e4a5ab1c): separate click/reference gain, route-rate synthesis, owner/kind/ID leases and actual playback completion. A late completion cannot release a newer owner. Reject whole input windows overlapping a reference or its recovery period; selectively mask scheduled clicks. Synthetic contamination check rejects a window ending *after* the cutoff but starting inside it, accepts the next clean block and verifies the mask leaves other samples intact. | Zero-volume metronome then audible Pitch Challenge, skips, interruptions and reference-only speaker/headphone runs. A time mask is not acoustic echo cancellation; recovery is not calibrated to every room. |
| 4 · Voicings / catalogue | Require the defining fifth for power chords: **0/223** root-only results instead of 3/224 in the original search. Written and sounding forms share a capo conversion. Pop Four resolves all four steps in each tested Standard E, Drop D, four-string bass and seven-string context. Missing playable shapes are reported instead of silently using Standard E. | Cross-check diagrams, sounding names and strums on real non-standard and re-entrant instruments. |
| 4 · Games / pacing | [Validated pool and session rules](https://github.com/winstonhuangHZ/guitar_tuner/commit/62919f1b1b4913c484efc5096b5572a45ff31df1): Standard E gives **192** supported root/quality pairs at the same search cap vs 46 handwritten. This is not 192 unique sounds. Cache the searched pool off the UI thread, filter equivalent distractors and freeze session identity. Hunt records **0 independent / 4 revealed** and no mastery for four hints. Pause active deadlines, shorten Time Attack feedback per prototype and make Hunt advancement explicit. | Real keyboard/touch pacing, background/resume, replayable pitch pairs and visual or accessibility checks on both platforms. |
| 5 · History / settings | [Restoration](https://github.com/winstonhuangHZ/guitar_tuner/commit/4a50bda73ef75199e60eb5cb5cfe0e28c83ed903): typed built-in vs custom selections resolve after loading both stores. Reset invalid locks and flush settings on lifecycle boundaries. Tuner attempts exclude practice/output and retain open pitches, capo, A4 and selected tolerance; legacy thresholds are distinguished. | Immediate-quit and preferred-device restoration with real app state on macOS and iOS. |
| 5 · Journal | [Storage](https://github.com/winstonhuangHZ/guitar_tuner/commit/a3a5947ff794c5ce51e81b70513d46c1b693db4b): serial off-main, coalesced atomic snapshots, prior-good recovery, bounded recent sessions/games and semantic review keys. Checks cover v1/v2 migration, a 200-record burst with a 25-entry test cap, JSON round-trip, quoted CSV metrics/duration, malformed input, recovery, review reset vs clear and write errors. A detached rescue copy protects unreadable data on the next ordinary save. | Very large real histories, forced termination during I/O and a live English↔Simplified Chinese switch. CSV is a human-readable export; JSON is the lossless re-import path for retained records. |
| 6 · Scoring / cache | Stable tempo order, last explicit event at a shared tick wins. Four beats at 150 and 180 BPM now match mido at **1.600000 s** and **1.333332 s**. Report power dyads, ranked candidates, evidence and abstentions; use the production probable boundary (0.4). The quiet fixture counts wrong frames rather than passing on four good rows alone. Cache keys cover code revision, binary, inputs, flags and scorer; both outputs must match. | Inspect actual archive tempo maps and rerun before revising historical results. Offline throughput is not end-to-end latency. |
| 6 · CI | [Native and portable workflow](../.github/workflows/engineering-checks.yml). Fail closed on missing executable, empty disassembly, missing callback factories or emitted isolation checks. Test parser fixtures for both architectures. Build with Swift 6, run full checks including native FFT paths, validate bundle/signature/locales and launch the iOS simulator with a liveness and screenshot check. | A simulator proves launch only. An Intel parser fixture is not an Intel application build. No automated screenshot judgement is implied. |

## Why the live re-strum gate did not change

The original RMS gate and an **offline-only** short-hop experiment answer different questions.
The gate reports eligibility to rearm within 400 ms. The experiment reports a short-time event from energy
and first-difference energy against five prior hops. Neither measures correctly recognised musical answers.
The repeated fixture uses E, C, D and Am downstrokes at 48 kHz, ten phases each.

| Second attack delay | Existing gate, 70% / 100% | Experimental event, 70% / 100% | Experimental median detection at 70%, hits only |
| --- | --- | --- | --- |
| 300 ms | 0/40 · 2/40 | 29/40 · 40/40 | 52 ms |
| 500 ms | 12/40 · 40/40 | 40/40 · 40/40 | 28 ms |
| 800 ms | 40/40 · 40/40 | 40/40 · 40/40 | 15 ms |

The short-hop experiment detected **0/40** at 30% and 300 ms. At 70% it found a second event on
20/20 nested E↔E7 and 10/10 adjacent E→C mixes at each delay. Its no-second-attack controls had
zero extra events in 70 cases per delay. These are correlated phase shifts of synthesised signals,
not independent performers or a false-positive estimate for a room. Keep it outside the app
until long decays, room noise, speaker-only controls and real re-strums show a net benefit.

## Reproduce and interpret the evidence

Use a clean, trusted checkout with Swift 6 and Python with `mido==1.3.3`. The review runner defaults to the
historical candidate; **pass the full revision** to test the current checkout.

~~~sh
python3 Scripts/test_audio_callbacks.py
python3 Scripts/benchmarks/test_scoring.py
python3 Scripts/check-localizations.py
python3 Scripts/review-probes/verify-ui-expressions.py
python3 Scripts/review-probes/audit.py . --commit "$(git rev-parse HEAD)" --existing --strict
~~~

Seven Python scorer tests and five callback-parser tests pass. The portable run excludes the two native FFT groups. The isolated UI-expression probe covers
18,174 target presentations across 42 presets, not SwiftUI rendering. Localisation checks validate
581 keys per language, 358 literal lookups and both plists; they do not verify grammar or clipping.
At [the earlier journal checkpoint](https://github.com/winstonhuangHZ/guitar_tuner/actions/runs/49071015353/job/150944339238),
the Apple Silicon job passed 11,634 native assertions, inspected six audio closures and checked both packaged locales.
Use a fresh run for any later build; counts vary as tests are added.

## Physical evidence still needed

1. On a matched Intel Mac, keep the route, gain, room, distance, tuning and microphone mode fixed.
   Counterbalance diagnostic logging off/on as ABBA and BAAB on the same build, then compare revisions
   with logging fixed. Compare single channels against the existing average before altering the default.
2. Counterbalance six strings, normal and quiet attacks, long tails, immediate switches, sympathetic
   resonance, muted controls and repeated chords. Count independent attacks and eligible time, first raw
   and stable lock, held-only time, wrong strings, octave errors, input drops and false acquisitions per quiet
   minute. Label audible end independently of MIDI note-off.
3. Use a common monotonic clock from tap through analysis, delivery and actual presentation.
   Report p50/p95/p99, missed deadlines, CPU and frame hitches. Change one UI load at a time at a fixed size;
   a timer callback is not proof that a frame was displayed.
4. Run iPhone speaker/headphone and interruption tests, Mac workspace plus menu-bar tests, and
   output-only controls with fresh histories. A single stale credit, self-grade or hold jump blocks promotion.
   Retain counts and inconclusive trials; no app-default raw recording is required.
