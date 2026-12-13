# Refinement after the first checkpoint

DSP integration: `86d0b33b3e0a5ee5cf34a5907716a95d14114d01`. The [checkpoint](../README.md) remains the baseline for this pass. This is a refinement candidate, not a change to v0.9.0.

## Chords: fewer wrong names, more abstention

The revised detector abstains when an independently supported non-chord tone competes with the candidate's weakest defining tone. It also lowers confidence on ambiguous cases. The 04/05 players and external IDMT/GADA controls were not tuned against, but had already been evaluated on the checkpoint. This pass reuses them, rather than claiming a new blind holdout.

| Live-card replay | Checkpoint | Refined |
| --- | ---: | ---: |
| GuitarSet exact on all 36,577 eligible frames | 15,210 (41.6%) | **14,898 (40.7%)** |
| Correct among returned names | 53.3% | **56.9%** |
| Wrong names | 13,327 | **11,287** (−15.3%) |
| Exact on complete triads | 8,283/10,918 | **8,189/10,918** |
| Exact on held-out players from the first round | 4,750/10,628 | **4,641/10,628** |
| GADA exact; IDMT external exact | 76/79; 872/880 | **unchanged** |
| IDMT single-note false chord names | 2/3,120 | **unchanged** |

**97.8% of previously correct frames stayed correct.** The decrease in wrong names comes largely from withholding labels, not identifying more chords overall. Correct first hit within 200 ms moved from 258 to 245 of 1,141 changes, and transitions to or from a blank label rose from 8,218 to 9,734. This prefers fewer misleading names over constant labelling. [Raw results](chords-raw/) · [Live-card results](chords-display/).

## Tuner: one-frame guard for near-noise-floor jumps

The tracker can defer a single weak proposal to switch to a lower harmonic relation when the preceding period is independently still supported. The raw estimate remains visible in the diagnostic stream. A persistent new note can be accepted on the next tick.

- On MDB, screening all 58 archived raw streams and replaying the 11 possible trigger streams reduced the **steady maximum absolute error from 1,901¢ to 1,203¢** and restored 45 fresh readings. Only one real passage triggered. The worst moving-pitch error did not improve. This is targeted screening plus replay, not a fresh end-to-end run of all 58 streams.
- On controlled low-level modulation, 229 spurious jumps became explicitly held readings, with no new delay in 528 controlled genuine switches. A genuinely ambiguous sustained note can still wait one tick by design.
- Repeating ±7¢ on the **fully integrated revision** gave identical summary measurements to the checkpoint in all three stages and both directions. The full 16-shift result remains the [checkpoint measurement](../PAIRED-SHIFT.md). [Targeted evidence and per-pair results](pitch/).

The original commits and benchmarks remain recoverable through the [ledger](../LEDGER.md). These are offline results; the physical microphone and room are still outside the test scope.

The integrated revision passed [11,447 portable checks](portable-checks.txt) and the [independent 173-gate quick comparison](runner-verified/summary.json), with zero regressions against the checkpoint. These gates are separate from the recorded-audio results.
