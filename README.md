<p align="center">
  <img src="Resources/AppIcon.iconset/icon_128x128@2x.png" width="96" height="96" alt="Guitar Toolkit app icon">
</p>

<h1 align="center">Guitar Toolkit</h1>

<p align="center"><strong>Tune up. Learn the fretboard. Practise what you play.</strong></p>

<p align="center">A free, open-source guitar tuner and practice toolkit for macOS and iOS, built natively with Swift and SwiftUI.<br>
No ads. No subscriptions. No account required. Audio processing stays on your device.</p>

<p align="center">
  <a href="https://github.com/winstonhuangHZ/guitar-toolkit/releases"><img src="https://img.shields.io/github/v/release/winstonhuangHZ/guitar-toolkit?include_prereleases&amp;sort=semver&amp;label=release&amp;color=216e4e" height="20" alt="Latest release version"></a>
  <a href="#macos"><img src="https://img.shields.io/badge/macOS-14%2B-57606a" height="20" alt="macOS 14 or newer"></a>
  <a href="#iphone-and-ipad"><img src="https://img.shields.io/badge/iOS-17%2B-57606a" height="20" alt="iOS 17 or newer"></a>
  <a href="LICENSE"><img src="assets/badges/mit.svg" width="78" height="20" alt="Licence: MIT"></a>
  <a href="#quick-start"><img src="assets/badges/swift.svg" width="64" height="20" alt="Swift 6 required"></a>
  <a href="docs/SUPPORT.md#bitcoin"><img src="assets/badges/bitcoin-support.svg" width="108" height="20" alt="Support via on-chain Bitcoin / 比特币链上支持"></a>
</p>

<p align="center">
  <a href="https://github.com/winstonhuangHZ/guitar-toolkit/releases"><img src="https://img.shields.io/badge/Download_for_macOS-216e4e?style=for-the-badge&amp;logo=apple&amp;logoColor=white" alt="Download for macOS (Apple Silicon and Intel)"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#what-you-can-do">Features</a> ·
  <a href="#development">Development</a>
</p>

<p align="center">
  <a href="assets/screenshots/tuner-macos.png"><img src="assets/screenshots/tuner-macos.png" width="880" alt="Guitar Toolkit on macOS tuning the low E string, with pitch deviation in cents and string targets"></a>
  <br><sub>Real-time chromatic tuning on macOS.</sub>
</p>

### More than a tuner

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="assets/screenshots/chord-practice-macos.png"><img src="assets/screenshots/chord-practice-macos.png" width="420" alt="Chord Practice showing an F-sharp major barre chord and note-by-note feedback controls"></a>
      <br><strong>Chord Practice</strong>
    </td>
    <td width="50%" align="center" valign="top">
      <a href="assets/screenshots/fretboard-macos.png"><img src="assets/screenshots/fretboard-macos.png" width="420" alt="Interactive fretboard showing the notes of A minor pentatonic across the first twelve frets"></a>
      <br><strong>Interactive Fretboard</strong>
    </td>
  </tr>
</table>

## Quick start

**macOS:** Download the beta from [GitHub Releases](https://github.com/winstonhuangHZ/guitar-toolkit/releases). Pick **Apple Silicon** for an M-series Mac or **Intel** for an Intel Mac. Unzip it, move Guitar Toolkit to Applications, and allow microphone access when prompted. If macOS blocks the beta, you can build it from source below.

**iPhone and iPad:** Build from source with Xcode. There’s no iOS download on GitHub Releases.

### macOS

To build from source, you’ll need **macOS 14+** and **Swift 6**.

```bash
git clone https://github.com/winstonhuangHZ/guitar-toolkit.git
cd guitar-toolkit
./Scripts/make-macos-app.sh
open "build/Guitar Toolkit.app"
```

Select your tuning and pluck one string at a time. Use the **menu bar** or **Mini Tuner** for quick checks.

### iPhone and iPad

Requires **iOS 17+**, a Mac with **Xcode 16 or newer**, and [XcodeGen](https://github.com/yonaskolb/XcodeGen). From the repository root:

```bash
brew install xcodegen
cd Platforms/iOS
xcodegen generate
open GuitarTuner.xcodeproj
```

Select the **GuitarTuner** scheme. To install on your device, connect it to your Mac, choose your Apple account’s team under **Signing & Capabilities**, then build and run.

<details>
<summary>Manual Xcode setup without XcodeGen</summary>

Create a SwiftUI iOS app target, set its deployment target to iOS 17, and add this checkout as a local Swift package. Link the `GuitarTunerUI` and `GuitarTunerKit` products. Use [the app entry point](Platforms/iOS/GuitarTuneriOSApp.swift) in place of the generated app entry point, add the [app assets](Platforms/iOS/Assets.xcassets), and set the microphone usage description from [the supplied Info.plist](Platforms/iOS/Info.plist). See [localisation setup](docs/LOCALIZATION.md) for the app-level resources.

</details>

## What you can do

| Tool | Use it to |
| --- | --- |
| **Tuner** | See which note is sounding, how far it’s off in cents, and which way to tune. Choose chromatic, automatic string matching, or a locked string. Set a capo, change the A4 reference pitch, or play a reference tone. Inspect the input level and spectrum when a reading looks wrong. |
| **Tuning library** | Switch between Standard E, Drop D, DADGAD, open tunings and extended-range presets. Bass, ukulele, mandolin and other instruments have presets too. Save a custom tuning or bookmark one you use often. |
| **Chords and scales** | Browse voicings for your tuning, find a chord from fret positions, and map scales across the fretboard. Listen to a reference chord or compare a strum with the expected notes. Fingering suggestions are estimates; the microphone can hear pitches but can’t tell which string produced the same pitch. |
| **Metronome and progressions** | Tap in a tempo, subdivide beats, and practise grouped odd metres. Play through a built-in progression, transpose it, or build your own and import or export it as JSON. |
| **Games and ear training** | Race the clock in Chord Time Attack, find notes in Fretboard Hunt, or compare tones in Pitch Challenge. Practise intervals, rhythm, scales, chord shapes and more in untimed exercises. |
| **Bend Trainer and Practice Journal** | Play your starting note, let the trainer lock onto it, then bend towards a target interval without taking a hand off the guitar. Review and export practice summaries locally. |
| **[Guitar Setup](docs/GUITAR_SETUP.md)** | Check neck relief and string height, compare measurements with a saved baseline and review intonation for your bridge. |
| **Instrument tools** | Compare an open string with the fretted 12th-fret note, estimate string tension, calculate capo transpositions, or explore the circle of fifths. |

The interface has system, light and dark appearance options, with English and Simplified Chinese localisation. [Some secondary text is still English.](docs/LOCALIZATION.md)

### Audio and privacy

Microphone input is analysed in memory using AVAudioEngine and an on-device Swift signal-processing pipeline. The app does not save raw audio. Settings, tuning history and practice summaries are stored locally; recording practice summaries is optional. Listening-only exercises can be used without giving the app microphone access.

## Tuner accuracy and chord recognition

**Sub-cent pitch estimation under controlled conditions.** In v0.9.0, all 2,184 fresh raw estimates on settled, clean generated plucks were within **0.05 cents** of the known pitch.

| Offline test | Result |
| --- | --- |
| **Single notes** · GuitarSet acoustic recordings | Readings within 5 cents rose from **46.3% to 47.4%** of eligible frames from v0.9.0 to v0.10.0. |
| **Chord recognition** · GuitarSet acoustic accompaniment | Exact chord matches rose from **15.7% to 40.7%** of eligible frames from v0.9.0 to v0.10.0. |
| **Octave tracking** · Recorded acoustic notes and a separate decay test | The algorithm selected for v0.10.1 reduced near-octave errors from **126 to 81** on a subset of GuitarSet recordings. The final fix reduced wrong readings held during decay from **44 to 0** in a separate controlled test. |

These are offline results, not live microphone measurements. See the [technical benchmark](docs/TUNER_BENCHMARK.md) for charts, test conditions and the September comparison.

## Development

| Area | Where to start |
| --- | --- |
| Signal processing, chord analysis, tunings and practice logic | [GuitarTunerKit](Sources/GuitarTunerKit) |
| Shared SwiftUI views and localisation | [GuitarTunerUI](Sources/GuitarTunerUI) |
| Desktop app, menu bar and Mini Tuner | [GuitarTunerMac](Sources/GuitarTunerMac) |
| iOS app, resources and project generation | [Platforms/iOS](Platforms/iOS) |
| Executable checks and local build tools | [GuitarTunerChecks](Sources/GuitarTunerChecks) · [Scripts](Scripts) |

On macOS, from the repository root:

```bash
swift run GuitarTunerChecks
python3 Scripts/check-localizations.py
```

To run the desktop app without packaging it, use `swift run GuitarTunerMac`. The [native verification checklist](docs/GAME_VERIFICATION.md) covers app interaction, audio and accessibility checks that source inspection alone can’t establish. The [Guitar-TECHS report](reports/guitar-techs/RESULTS-zh.md) covers offline guitar-audio evaluation, not live microphone reliability.

If tuning gets stuck at **No signal**, first open the packaged app and check its microphone permission and input device in macOS settings. Try a single, clean pluck with the other strings muted. Quiet signals, sympathetic resonance and input processing can still affect live readings. When reporting a problem, include your OS, app commit, input device or interface, instrument, tuning and reproducible steps. An audio clip is optional; only share one you’re comfortable making public.

Contributions are welcome. See the [product roadmap](docs/PRODUCT_ROADMAP.md) for planned work, and describe how you verified your change when opening a pull request.

## Licence and credits

Guitar Toolkit’s original code and documentation are available under the [MIT License](LICENSE). See [third-party notices](ThirdParty/README.md) for community chord data and other acknowledgements. Repository licensing does not change the terms of external datasets.

[Support development / 支持开发](docs/SUPPORT.md) · [![Support via Lightning / 闪电网络支持](assets/badges/lightning.svg)](docs/SUPPORT.md#lightning)
