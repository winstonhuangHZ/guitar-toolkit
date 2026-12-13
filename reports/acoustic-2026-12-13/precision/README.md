# Tuner precision benchmark · v0.9.0

This follows the [acoustic tuner and chord audit](../README.md). The earlier report asks whether the app found the right note or chord in recordings; this report asks how accurately it measured pitch when a frequency reference was available. The shipping app and its DSP were not changed.

| Evidence | What it can show |
| --- | --- |
| [Mathematical calibration](CALIBRATION.md) | Known F₀ on 756 generated clips, compared frame-for-frame with [25 September](https://github.com/winstonhuangHZ/guitar_tuner/commit/255e1a26846f16a5e9cfaf150d92c0ed575e432e). Clean pluck steady gauge max **0.05¢**; noise at nominal 15 dB gave **P95 1.55¢**, **max 3.45¢** in the steady window, and **max 11.75¢** in decay. |
| [MDB-stem-synth](PUBLIC-DATASETS.md) | 58 resynthesised electric-bass stems with time-aligned F₀. In stable windows in the guitar-range overlap, fresh stabilised estimates had **P95 2.59¢**, with **53 octave slips** and max **1,203.60¢**. No six-string guitar stems were present. |
| [IDMT-SMT-Guitar](PUBLIC-DATASETS.md) | Real isolated guitar plucks. The usable annotated single-note subset was recorded from electric guitar. On steady chromatic frames, **3,928/3,943** note identities matched; **15** were an octave wrong. It measures tracking and jitter, **not cents accuracy**: there is no calibrated F₀ reference. |
| [GuitarSet and isolated acoustic recordings](../README.md) | The original evaluations remain separate. GuitarSet supplies time-varying acoustic note contours; the isolated fretboard set supplies nominal pitch labels, not calibrated frequencies. |

**Practical takeaway:** The clean arithmetic is not the main issue. The release held quiet clean notes much more often than September, but noise late in the note and strong partial stretch can still shift the reading. The moving-pitch corpus also exposes occasional octave slips even in annotated steady windows. A single worst-case cents claim would misrepresent these conditions. The next defensible hardware claim needs a known reference routed through a physical device, plus recorded room and input settings.

The two reports link to corpus manifests, per-frame results and reproduction instructions. No upstream audio or labels are bundled.
