# ADR-001: Acoustic guitar octave detection

**2026-12-13. Revised Multi-source selected for v0.10.1 beta.** Revised Multi-source is the only algorithm selected for a future main-branch PR. The maintainer approved the beta after offline validation and CI, with physical microphone testing still pending. This is a release-specific exception, not a change to the standard validation gates. “Accepted” refers to which algorithm continues, not to usability in a released app.

## Context and what we learned

- The v0.10.0 acoustic GuitarSet audit found 270 near-octave errors in 116 note events. A candidate integration baseline reduced this to 186 (270 → 186 overall and 126 → 104 on previously reserved players 04–05). Most original failures started in the raw estimate. Apparent lower harmonics could be real notes, another string, or imperfect annotation. Keep those cases visible.
- Six standalone approaches then competed against that same fixed integration baseline. Multi-resolution led the shortlisted variants on reserved GuitarSet frames, 104 → 79 versus 81 for Revised Multi-source. That ranking reversed under a fresh weak-fundamental challenge: 167 versus 14 false octave flips among 229 previously correct readings. The original multi-source revision looked even better on GuitarSet (72) but lost 480/480 previously correct weak-low control frames. It is rejected, not an alternative implementation of this decision.
- On recorded isolated acoustic plucks, baseline 77 octave frames fell to 70 with multi-resolution and 66 with Revised Multi-source; neither lost an existing correct reading in that cohort. The latter also improved 47 → 44 on downward splices of recorded notes. The recordings used in those splices were real, but the transitions were constructed. AG-PT-set palm-mute/harmonic samples did not distinguish the finalists. The earlier percussion pilot still produced pitches in 83/300 windows. Linux replay cost was about 10% higher for Revised Multi-source; actual device cost is unverified.
- Onset-aware tracking is a latency experiment (120 → 70 ms median on its one-fret controls), not an octave fix. Other approaches helped overlapping cases, so separate scores are not additive; stacking them is not justified.

## Repositories and evidence

| Algorithm | Ref | Exact tested source | Published snapshot | Status |
| --- | --- | --- | --- | --- |
| Multi-candidate NSDF | [research/tuner-multi-candidate-nsdf](https://github.com/winstonhuangHZ/guitar_tuner/tree/research/tuner-multi-candidate-nsdf) | `cf90db3` | `87d48ee` | Research only |
| Harmonic consistency | [research/tuner-harmonic-consistency](https://github.com/winstonhuangHZ/guitar_tuner/tree/research/tuner-harmonic-consistency) | `52d0aa8` | `9f1995b` | Research only |
| Subharmonic rejection | [research/tuner-subharmonic-rejection](https://github.com/winstonhuangHZ/guitar_tuner/tree/research/tuner-subharmonic-rejection) | `fc275cf` | `5e4cb36` | Research only |
| Onset-aware tracking | [research/tuner-onset-aware](https://github.com/winstonhuangHZ/guitar_tuner/tree/research/tuner-onset-aware) | `ce27a85` | `8afc0f1` | Research only |
| Multi-resolution | [research/tuner-multi-resolution](https://github.com/winstonhuangHZ/guitar_tuner/tree/research/tuner-multi-resolution) | `7fd8401` | `1ee0211` | Research only |
| Revised Multi-source | `fix/tuner-revised-multisource` | `94a5041` | This branch | Selected, no merge |

All five alternatives remain read-only research branches for this decision. Published branches are tree-verified source snapshots on the same public baseline. The tested experiment commits and their exact history remain in the [six-way reproduction archive](https://github.com/winstonhuangHZ/guitar_tuner/tree/b107677be46633a4a04bea6797d2367ecf2248fb/reports/acoustic-six-way). See also the [independent finalist evaluation](https://github.com/winstonhuangHZ/guitar_tuner/tree/f45bc80befaff75d2844dc8f85b161b2bfe7f4e7/reports/acoustic-finalists).

## Current blocker and next step

In a new 108-clip generated attack-to-silence test, the frozen revised scorer corrected 266 upper-note frames. After a corrected reading, it held the old octave in **44 subsequent readings across 12 of 36 upper-note clips** (within 200 ms of a correction). The weak-low group also produced one new fresh wrong-octave reading. Raw pitch, level, gate and clarity were unchanged in this replay: the correction arrives after tracking, so the stabiliser can hold its prior register. These are deliberately difficult generated cases, not real-world incidence estimates.

Keep the candidate pinned while reproducing and fixing that transition. Require no new wrong held octave in these fixtures and confirm on new, reserved clips. Next, repeat the false-flip, precision, coverage and native-microphone gates in [the playbook](VALIDATION.md). Retain earlier raw evidence; no threshold change may be evaluated solely on the failing fixtures it was designed around. Physical mic testing and explicit merge approval are required even if branch CI passes.

### Handoff fix (follow-up)

The candidate now separates the published register from its internal hold anchor. [Paired offline replay](../../reports/acoustic-revised-hold/HOLD-FIX.md) reduced the original wrong-octave holds from 44 to zero and kept all 266 fresh corrections. It did not change the fresh weak-fundamental false positives. The original results above remain as historical evidence. Engineering CI subsequently passed. The maintainer explicitly approved this beta with physical microphone validation deferred; later versions should still follow the usual release gates.
