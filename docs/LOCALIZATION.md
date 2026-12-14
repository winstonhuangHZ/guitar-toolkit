# English and Simplified Chinese

Guitar Toolkit follows the system or per-app language. English is the fallback. The shared SwiftUI target owns the interface strings in its SwiftPM resource bundle, including labels used by the macOS app. Each app also has an InfoPlist localization for its display name and microphone prompt.

## Change the display language

- **iPhone / iPad:** Open **Settings → Apps → Guitar Toolkit → Preferred Language** (on iOS 17, look for **Guitar Toolkit** directly in Settings). Select **简体中文** or **English**. If the language row is absent on an older build or system, add your second language in **Settings → General → Language & Region** and check again. You can keep your current system language first.
- **Mac:** Open **System Settings → General → Language & Region → Applications**, add **Guitar Toolkit**, then choose **简体中文** or **English**. Quit and reopen the app.

The app has no separate language switch. The language setting does not change note names or stored measurements.

| Area | Covered in this pass |
| --- | --- |
| Workspace and navigation | Mac sidebar, iPhone workspace controls, onboarding, and Mac window and menu commands |
| Tuner | Live state, input mode, target, spectrum and signal details, and menu-bar and Mini Tuner controls |
| Tuning library | Search, categories, selection, favorites, and custom tuning editor. Search accepts translated category terms alongside existing terms. |
| Games | Hub, Time Attack, Fretboard Hunt and Pitch Challenge setup, prompts, and feedback |
| Practice | Activity chooser, common quiz prompts and outcomes, journal controls, and hands-free Bend Trainer instructions, states and metrics |
| Settings | Categories, appearance, input, capo, tuning, history, and app privacy and permission copy |

Note names, chord symbols, tuning preset names, artist identifiers, user content and stored data keys retain their existing values. Older saved generated questions, some generated answer explanations and detailed diagnostics, individual metronome and theory tools, instrument profiles, progression editing, and third-party license text still have English copy.

## Verify

Run `python3 Scripts/check-localizations.py` to check key parity, format arguments, plural resources, and app metadata. For manual Xcode setup, add the localized `InfoPlist.strings` files under `Platforms/iOS/Resources` to the app target as variants and declare English and Chinese (Simplified) in the target's localizations. XcodeGen includes these resources from the project specification.

Build macOS with `./Scripts/make-macos-app.sh debug`. In the resulting app, check for the SwiftPM resource bundle and both app-level `.lproj` folders under `Contents/Resources`. Launch in English and Simplified Chinese. Check the sidebar, menu-bar tuner, VoiceOver labels, tuning search, one completed challenge, and Bend Trainer's locked-note state. Generate and run the iOS target, switch the app language in system settings, then check the microphone prompt, Practice and Settings. The bare `swift run GuitarTunerMac` entry point uses SwiftPM's resource lookup and the terminal's microphone attribution.
