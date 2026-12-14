# Browser smoke and visual review

Optional integration test, separate from the Node checks. From `Platforms/Web`,
use a Python 3.10+ virtual environment:

```sh
python3 -m pip install playwright
python3 -m playwright install chromium
python3 tests/browser_smoke.py
```

Use `--chromium /path/to/chromium` or `CHROMIUM_PATH` to select an installed
Chromium instead of the Playwright browser. The test serves this directory on
an ephemeral loopback port. Each profile gets a fresh context with no site
data. Output goes to a new temporary directory unless you specify `--out`;
use an empty directory to avoid mixing captures. Use `--profile phone` to
repeat one case. A nonzero exit indicates failure. A partial JSON record is
not proof of a pass.

| Profile | CSS viewport | Input | Theme | Motion |
|---|---|---|---|---|
| desktop | 1280 × 900 | mouse, keyboard | dark | default |
| phone | 390 × 844 | touch emulation | light | reduced |
| compact | 320 × 568 | touch emulation | dark | reduced |
| reflow | 640 × 400 | mouse, keyboard | light | reduced |

The reflow profile halves a 1280 × 800 layout and renders at DPR 2. It
approximates the space available at 200% zoom, not browser zoom itself.
Each JSON records browser and Playwright versions, observed request paths,
accessibility-tree control counts, and viewport, document and main widths.
The check rejects external requests, non-GETs, WebSockets, failed HTTP
statuses, page or console errors, unnamed checked controls and horizontal
page overflow. It is not a full privacy or accessibility audit.

- Tuner: inject a permission rejection. Delay a test stream until after
  Cancel and again until after navigation. Confirm late tracks end. Then
  send a looping synthetic 110 Hz mono WAV through Chromium's fake capture
  device and the real web detector; expect A2 in tune. Stop and navigate
  away separately, checking track lifetimes.
- Chords: search F#, inspect F♯, verify a staggered oscillator start per
  sounding string, then play one fret. Audio scheduling is not a listening test.
- Practice: select 7/8, tap twice to change tempo, run and stop the click.
  Check repeat taps on one A do not inflate Hunt progress. Answer question
  one in Time Attack, pause and resume. Use the scheduled pitch pair to
  answer Pitch Challenge and verify the score.
- Setup: enter 2 mm relief, reload and verify the warning, measurement and
  appearance persist. Change to 0.25 mm and verify that warning clears.

## Manual review alongside the seven PNGs per profile

Compare against [the native screenshots](../../../assets/screenshots/).
Look for the same dominant note inside the dial, quieter cent/Hz readouts,
a compact target row, blue sidebar selection, a large chord name and
diagram with notes beside it, and high E above low E on the neck. On small
screens the sidebar becomes bottom navigation; scroll to check access to
every action, especially below the keyboard. Check focus visibility, labels,
contrast, reduced motion and actual 200% browser zoom. Test with VoiceOver,
Safari on an iPhone and a real guitar over HTTPS. Confirm microphone
permission recovery, quiet strings, audible metronome and strum timing and
that switching tools ends capture. No native accuracy figures carry over.

## Verification snapshot · 14 December 2026

Playwright Python 1.62.0, headless Chromium 143.0.7499.0, Linux. All four
profiles exited successfully. Each fetched 14 distinct local paths; no
external calls, uploads, page or console errors, unnamed checked controls
or document/main horizontal overflow were observed in those flows.
All four profiles exposed the same control counts for each captured state:
Tuner 21, Chords 73, Metronome 32, Hunt 50, Time Attack 17, Pitch Challenge
16, Setup 19. Counts include navigation and are observations, not baselines
to enforce after UI changes. Real hardware and browser checks above remain open.
