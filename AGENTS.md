# Guitar Toolkit workspace rules

These rules apply to this repository. Read the relevant product or engineering document before changing behaviour. Keep unrelated user changes intact. Review the branch, its base, and open changes before assigning work.

## Branch and release discipline

- Give each DSP hypothesis its own branch and worktree, based on a pinned reference SHA. Use one owner per overlapping module. Do not stack unrelated experiments or change scoring to improve a candidate's result.
- The acoustic octave decision is recorded in [ADR-001](docs/dsp/ADR-001-acoustic-octaves.md). Only **Revised Multi-source**, on `fix/tuner-revised-multisource`, is eligible for an eventual PR to main in this round. The other five branches are research archives; never merge or cherry-pick their implementations into main as part of this decision.
- Eligibility is not approval. Do not merge, tag, publish a release, or move another branch without an explicit owner request. Keep the decision, archived experiments, candidate status, and shipped version distinct. Do not use force-push to reconcile experiment history.

## DSP evidence

- Read the [DSP validation playbook](docs/dsp/VALIDATION.md). Every performance claim needs original and tested SHAs, protocol and input hashes, raw/held/stable/display results, and the actual scope of verification.
- Freeze the implementation and evaluation protocol before looking at reserved data. Repeatedly consulted results become development evidence. Use a fresh cohort for confirmation.
- Count both rescued and newly wrong readings, octave direction, affected note events, missing and held readings, false positives, genuine note changes, acquisition latency and cost. Never turn abstention into a correct result.
- Benchmark clean precision, weak fundamentals, extra ringing strings, intentional octave changes, decay to silence, unpitched controls, and independent real audio. Use known or calibrated F0 for cent accuracy; never use nominal MIDI for that claim.
- Offline replay, native CI and a live mic test are separate gates. A pass in one never implies a pass in the others. Publish scripts and evidence, not restricted source audio.

## Before asking to merge

Keep the working diff focused. Link tests and outstanding blockers in the PR. For a tuning change, keep the chord, menu-bar and locked-string checks in scope for verification without changing those features. Do not advertise accuracy or robustness beyond what has been measured.
