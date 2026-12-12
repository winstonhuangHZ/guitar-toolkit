# Guitar Toolkit: glanceable interface

Design priority: someone holding a guitar should spot the note, chord, score or tempo
before reading instructions, settings, or secondary statistics. The monochrome palette
stays; importance is communicated by scale, weight, placement and text, not colour alone.

| Role | Default type | Where it applies |
| --- | --- | --- |
| Musical target / main result | 48 pt, bold | Current chord, score, target note, tempo, session result |
| Important secondary readout | 32 pt, semibold | Countdown, progress count, bend target, selected tuning |
| Large interaction / supporting value | 24 pt, semibold | Chord choices, higher/lower, key feedback |
| Supporting context | Headline or callout | Streak, question count, hint, next steps |
| Label / metadata | Caption, secondary | Labels, shape metadata, supplemental details |

Display roles scale with Dynamic Type; paired metrics fall back to a vertical layout rather
than shrinking labels. Time Attack uses a single answer column at accessibility text sizes
and reveals the chord only after the player answers or skips. The tuner dial keeps a
geometry-bounded readout, with visibly larger cents and higher-contrast secondary text.
The menu-bar/mini tuner keeps a stable pitch readout in silence. No scoring, timing, audio
capture, playback, or DSP implementation changes are part of this pass.

## Native acceptance checklist

Capture light and dark appearances on a narrow iPhone and at the macOS minimum window
width. Repeat at the largest accessibility text setting on iPhone and in English/Simplified
Chinese. These are validation steps, not claims that screenshots already passed.

- **Time Attack:** score is more prominent than the countdown; score and countdown are
  above the prompt. Four choices (including a long chord symbol) stay readable. A correct,
  incorrect or skipped answer reveals the chord without leaking the answer early. Check
  keyboard 1–4, visible focus, tap, pause/resume, VoiceOver and the final score.
- **Fretboard Hunt / Pitch Challenge:** target or audio prompt is the first meaningful
  element; current count, timer and final result read before mistakes or replays. Verify
  marked-position rounds do not reveal the note; confirm touch and off-screen scrolling.
- **Chord practice / Progressions:** the sounding chord is legible before quality, shape
  count and sequence chips; the next chord remains distinct. Test a slash chord, capo,
  and a long quality name. Start/stop, preview and capture behave as before.
- **Bend / metronome / tuner:** read the bend target, deviation and BPM from playing
  distance. Play, sustain, and mute; check high-E tuning direction, small gauge bounds,
  and menu-bar pitch/cents. Verify Reduce Motion and signs/units at large text sizes.
- **Library:** long custom tuning names wrap; New tuning, Done, search and list remain
  reachable. Also verify VoiceOver reads values with their labels.
