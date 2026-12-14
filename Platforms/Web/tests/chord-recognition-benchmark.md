# Which detector should drive the web chord finder?

**Advance spectrum (A) for browser testing.** It recognised a strict majority of
windows on seven of eight recorded acoustic strums. Template (B) got five.
B did better across the entire synthetic library, but often mistook major and
minor chords with quiet thirds for power chords. Neither detector passed a
live microphone test as part of this comparison.

The criteria set before scoring were ≥75% exact on reserved clean major/minor
shapes, ≤5% named frames across single notes and noise, and ≥6/8 recorded
strict majorities. Desktop Node p95 below 12 ms was a performance target, not
a mobile guarantee. Missing recordings mean **unevaluated**, never a pass.

## Recorded strums

[The GADA demo](https://gingerpianist.github.io/GADA_demo_page/) provides
the eight 48 kHz mono WAVs named in the [runner](chord-recognition-benchmark.mjs).
Labels come from the publisher's filenames. Start 100 ms after the first
sample reaching 8% of peak magnitude, then take nine 8,192-sample windows
180 ms apart (start to start). At least five must have **both** the right root
and quality. A blank or a musically related alternative is not correct.

| Instrument | Am | C | Dm | F |
|---|---:|---:|---:|---:|
| TBJ0BS, A / B exact out of 9 | 8 / 5 | 5 / 5 | 5 / 6 | 9 / 9 |
| VintageV300VSB, A / B exact out of 9 | 9 / 9 | 8 / 4 | 3 / 3 | 5 / 4 |

A named **61/72** windows and got **52/72** exact (72.2%). B named **62/72**
and got **45/72** exact (62.5%). Eight windows were correct only for A and
one only for B. Both missed the majority on Vintage Dm. A called its opening
window B♭maj7, and lost the third on all four late Vintage F windows.
Those are concrete failure cases, not grounds for tuning to these clips.

These examples were previously used in native work. This is a new window
mask, **not** a direct comparison with the native 79-window replay. The 72
windows are correlated observations of eight strums, not 72 independent
recordings. No claim about continuous playing follows.

## Synthetic stress and controls

Every complete voicing in the native-derived web library is rendered with its
actual string pitches and doublings under clean, weak-fundamental and noisy
conditions. Major/minor shapes get one extra weak-third trial. The fixed
per-trial seed varies string level, partial decay, spectral slope, detuning,
stiffness and phase. These are steady decays after a staggered strum, not
recorded guitar attacks. No reference chord is passed to either detector.
Even-numbered pitch-class roots form development; odd roots were reserved
until both sources froze. Related transpositions can still share fingerings.
No thresholds were changed following reserved evaluation.

| Cohort (exact / eligible unless noted) | Spectrum A | Template B |
|---|---:|---:|
| Development, all qualities | 638/813 | 663/813 |
| Reserved, all qualities | 653/831 | 673/831 |
| Reserved, named coverage | 709/831 | 766/831 |
| Clean, all qualities | 214/265 | 237/265 |
| Weak fundamental, all qualities | 195/265 | 189/265 |
| Noisy, all qualities | 211/265 | 232/265 |
| Clean major/minor | 34/36 | 35/36 |
| Weak fundamental major/minor | 31/36 | 20/36 |
| Weak third major/minor | 33/36 | 15/36 |
| Noisy major/minor | 33/36 | 35/36 |
| Power chords, all conditions | 40/54 | 41/54 |
| Single notes falsely named | 0/60 | 0/60 |
| White noise falsely named | 0/60 | 0/60 |
| Non-fifth dyads named | 1/60 | 0/60 |
| Detector p95, warmed Node | 0.47 ms | 0.66 ms |

Rows after development refer to the reserved split; subsets overlap. A alone
was correct on 62 of 831 synthetic trials, B alone on 82. B returned a power
chord for 19/144 major/minor trials versus 0/144 for A. On actual power
chords A abstained 13 times and returned sus2 once; B never abstained but
returned sus2 ten times. Enharmonic or inversion ambiguity is not rescored.
The negative controls exclude fifths because power chords are valid targets.

## Reproduction

From Platforms/Web on little-endian Linux with Node 24.24.0 and FFmpeg 7.1.6,
supply the original WAV directory locally. Do not commit audio. Use a new
output directory for each run.

```sh
out=$(mktemp -d)
node tests/chord-recognition-benchmark.mjs dev chord-spectrum-candidate.js chord-template-candidate.js > "$out/dev.json"
GADA=/path/to/wavs node tests/chord-recognition-benchmark.mjs reserved chord-spectrum-candidate.js chord-template-candidate.js > "$out/reserved.json"
```

JSON contains file and PCM hashes, IDs, truth, predictions, quality confusion
counts (including wrong-root calls), per-call timings, and summaries.
The comparison uses raw outputs only, after 32 warm-up calls. Timing excludes
initialisation, copying, decoding, permission prompts and capture. A frame
itself spans 171 ms; CPU time is **not** acquisition latency. No temporal
smoothing, held labels, transitions, true silence, Safari or display lifecycle
is scored here. Hardware: Intel Xeon Platinum 8573C.

Web base: `43e34ecadd4ab1c7abfb36b92377609a983e8606`. These were uncommitted
candidate snapshots at evaluation, identified by SHA-256 rather than
attributing results to the unchanged base:

```text
spectrum  5449bf96a96850723d733dd141fc5c08108290085f556dfb4c14e06d2f212b61
template  c594e3571061c281c559fea90c4ae21aede2331aced577fa714fba9674c75628
scorer    0d43919a47d9fe6298c90599fdff24db03a30f6787ba6f7a4bd523248390babb
catalogue 73c08a2d04e776d57d0dc93e9358dfdd78367a63456bbcf785cb7861401132e8
dev mask  3b6041f28635cef14ef0727b5be4d4cb6b61dead16242d0c51f21268ded3780d
reserved  cc6868e64a095616c13b26f8e94c12da15ed6fbb7301ed85c72b59ab42b8902d
```

The mask covers ordered IDs, groups, targets and SHA-256 of each Float32
window. The reserved mask above includes GADA. Reuse is regression testing,
not fresh confirmation; collect new instrument and player groups before
making generalisation claims.
