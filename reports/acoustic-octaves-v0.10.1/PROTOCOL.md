# Acoustic octave-error investigation protocol

## Baseline

The released source is `83f2309af701725fc952d01a6c5bc7921a466c8c` (v0.10.0). Its analysis source is identical to the tested pre-release `86d0b33b3e0a5ee5cf34a5907716a95d14114d01`. The benchmark replays mono reference-mic files from [GuitarSet 1.1.0](https://zenodo.org/records/3371780), without native input EQ. It uses the existing scorer's monophonic selection: a single annotated note must span the full interval [frame end −150 ms, frame end +25 ms]; nearest voiced contour point within 6 ms. It counts a fresh stabilised estimate within 50 cents of either one-octave error. Held values and other large errors are tracked separately.

The v0.10.0 rerun produced **270/27,108 eligible frames** across **116 note events** in **77 recordings**: 81 high, 189 low. For **267/270** the raw estimate already had the same near-octave error. The other three raw estimates were still grossly wrong, but fell just outside the octave bucket. Frame counts are correlated, so treat long clusters and events separately.

## Diagnostic evidence

Per-row output preserves two different questions:

1. **What did the detector do?** A trace-only build records the selected NSDF path and whether the annotation-frequency peak was present and qualified. Its ordinary output must be identical to the release binary before any decision labels are used.
2. **What was present in the audio?** The independent microphone spectrum records support for individual partials; selected original pickup channels can corroborate a competing string. Lack of a partial is not proof the note was absent. Evidence that contradicts an annotation is marked separately and remains scored; no examples were deleted or relabelled.

## Candidate gate

Use players 00–03 for algorithm development. Use players 04–05 for the first integration check without selecting parameters against those results. They belong to the same corpus and have appeared in earlier release reports, so do not call them a new external test. Compare the same frame IDs and scoring denominator. A ↓ octaves count is not a correction if the tracker merely blanks, holds, switches to another gross error, or causes more missed notes.

- Target at least 20% fewer near-octave frames on 04–05 and a pooled reduction; report if the target is missed.
- Fresh coverage and eligible ±5-cent rate must not fall by more than 0.5 percentage points, pooled and on 04–05. Report wrong→right, right→wrong, and previous/octave→held separately.
- Include a time-to-two-fresh estimate for intentional octave changes, including weak fundamentals and overlapping decays. No forced continuity across genuine changes. Keep the existing precision/quiet/noise and isolated corpus safeguards. 
- Use the unmodified held-out and benchmark scorer for scored figures. Separate portable replay from Mac/iPhone live microphone behaviour. No source recordings are included.
