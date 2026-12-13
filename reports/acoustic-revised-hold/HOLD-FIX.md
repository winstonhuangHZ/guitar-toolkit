# Hold-after-correction regression fix

The selected Revised Multi-source scorer still controls **fresh** pitch decisions. A presentation-only latch may now reuse the corrected register during an existing hold. Two agreeing corrections are required to avoid extending a one-frame octave mistake. One sharply decaying frame may lose its proposal just before the gate closes; if the underlying pitch is unchanged in that frame, the previous correction remains eligible for the ensuing hold. The fresh result itself is not rewritten. A second unconfirmed frame, a distinct pitch, expiry or reset clears the latch. The stabiliser still owns the hold clock, raw history, gate and blanking.

| Replay | Result |
| --- | --- |
| [Original 108-case attack/decay repro](hold-audit-after.json) | Wrong held octave in the 200 ms after a correction: **44 → 0**, affected upper-note clips **12 → 0**. All **266** fresh corrections retained. One previous weak-low fresh misread remains; it no longer propagates into the hold. |
| [Separate 108-case paired handoff audit](handoff-after.json) | All 6,003 fresh/blank rows unchanged. Across 1,989 held rows, 93 corrected to the known register with zero new wrong holds. Held/blank flags and raw pitch, RMS, gate and clarity were unchanged. Includes real octave targets after short and expired holds. |
| Seeded octave switches | All 240 switch-case outcomes unchanged, including acquisition and fresh octave counts. |
| Recorded-pluck replay | The full reported outputs for 234 acoustic singles and 108 constructed octave switches are byte-identical to the archived finalist. |
| Prior weak-fundamental grid | Fresh classifications exactly unchanged; 14 false fresh octave flips remain on the 229 previously correct difficult frames. This is not a fix for fresh false positives. |

Compare the frozen predecessor `0ae4859e829ed8170b4d956ef292a6019aea48d0` with this revision using the precision CLI build command in [the original report](HOLD-REPLAY.md). The original repro still uses `e01d0877d10df5bf2c4eb5e8f6fbcabaf2633883` as its integration reference. For the paired handoff audit, use `python test-hold-handoff.py OLD_BINARY NEW_BINARY RESULT.json` (Python 3 and NumPy). For the recordings and weak grid, use the scripts and pinned corpus in the [finalist archive](https://github.com/winstonhuangHZ/guitar_tuner/tree/f45bc80befaff75d2844dc8f85b161b2bfe7f4e7/reports/acoustic-finalists). Generated audio is recreated from seeds and not stored.

Native build CI and live-microphone checks are separate gates. This revision is not approved to merge or release.
