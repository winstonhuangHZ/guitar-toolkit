# Guitar Toolkit for the web · v0.10.2-rc.2-web

The browser app lives in `Platforms/Web` and is separate from the Swift targets.
The interface follows [the native design](UI_HIERARCHY.md): the current note,
chord, score or tempo is more prominent than secondary controls. Desktop and
phone share the same tools, with a sidebar on desktop and bottom navigation on
small screens. The app does not need a backend, account or build step.

## What’s included

| Tool | Web preview |
| --- | --- |
| Tuner | Microphone input, native-style dial, automatic and string-locked targets, tuning presets, reference tones, capo and A4 adjustment |
| Chords | Native-derived chord shapes, interactive fretboard, guitar-like strum playback and a sequential mic check |
| Practice | Tap Tempo and metronome, Fretboard Hunt, Chord Time Attack and Pitch Challenge |
| Guitar Setup | Relief, height and intonation checks, profiles, baselines and model-specific repeat-check guidance |

The chord check listens for one string at a time; it is not live polyphonic
chord recognition. Menu-bar tuning, the full native practice library and the
full native localization catalogue are outside this preview. It leaves the
native Mac and iOS apps unchanged.

## Run locally

From the repository root:

```sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory Platforms/Web
```

Open <http://127.0.0.1:8080/>. For a deployed copy, use HTTPS and open it as
a top-level page; a plain HTTP LAN address or a host that blocks microphone
permissions cannot capture audio. Do not launch from a downloaded
`index.html` using `file://`: module loading will not work reliably there.

## Audio and privacy

Microphone capture starts only after a user action. Audio is processed in the
browser and is not uploaded. Stop capture from the tuner or navigate away.
Practice sounds and chord playback are generated in the browser. Saved
preferences and measurements stay in that browser’s storage; they are not
synchronised with the native app.

Browser capture and the web pitch detector are separate from the native audio
pipeline. Native benchmark figures do not describe the web version. Simulated
audio or browser automation does not replace a trial on a real phone and guitar.

## Validate

```sh
cd Platforms/Web
npm test
```

The [browser smoke test](../Platforms/Web/tests/browser.md) exercises the four
workspace routes and the three practice games with Chromium and synthetic audio.

A manual release pass should check real microphone permissions (grant, deny,
stop and return), input on laptop and phone, navigation without a mouse,
light/dark appearance, a narrow viewport at large text size and offline/local
data behavior. Verify `2 mm` at fret 8 in Guitar Setup shows remeasurement
guidance before any bridge adjustment.
