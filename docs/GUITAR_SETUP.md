# Guitar Setup

Open **Workspace → Guitar Setup** on Mac or **Practice → Tools and history → Guitar Setup** on iPhone and iPad. This is a worksheet for six-string guitars. The microphone can check pitch; it cannot measure a physical gap.

1. **Prepare.** Select the bridge type. Use your normal strings and tuning, in playing position. Record the gauge and any symptoms. The optional tension calculator needs the string’s mass per metre, not its diameter.
2. **Neck relief.** Capo fret 1, hold the bass string at the last fret and measure the gap above fret 8. A zero gap does not distinguish straight from back-bowed. Remove the capo and retune.
3. **String height.** With open strings, measure from fret 12’s crown to the underside of the two outside strings. Save a baseline before making changes. Enter 4 for 4/64 inch (1.5875 mm). The worksheet converts units; it does not convert between fret positions. For example, the Fender Telecaster guide below measures action at fret 17, so those figures do **not** belong in the fret-12 fields.
4. **Intonation.** Compare a normally fretted 12th-fret note with twice the open-string frequency. Repeat with the same attack. Enter the signed offset manually or select **Measure with the tuner** and **Use this reading**. A six-string guitar or custom six-string tuning, no capo and microphone access are required only for capture. Use string 6 for the bass side. Values within ±2 cents count as close for this check, not as a guarantee.
5. **Recheck.** Retune and revisit the previous steps. Compare the latest measurements with the baseline, then try the passages you actually play. Keep notes on feel, choking and buzz.

**Recommended next** changes as you record measurements: it points out missing readings, suggests saving a baseline before adjusting, and flags when a shared saddle needs another paired check. Guidance is available in English and Simplified Chinese; see [language settings](LOCALIZATION.md).

For adjustable individual saddles, a consistently sharp octave suggests more speaking length, flat less. A three-barrel bridge shares strings 6/5, 4/3 and 2/1. Check both before moving either: +6¢ and −6¢ are a compromise, not zero. On a Tune-o-matic, height adjustment and string length are separate. For acoustic, fixed or unknown hardware, record the result and seek model-specific advice. Stop if uncertain or anything resists. No screw-turn estimates, filing instructions or universal targets.

The current worksheet and step are saved on this device per instrument profile, open-string pitches, A4 and bridge type. The guitar name is a label, not a separate profile. Use separate instrument profiles for guitars that share a setup. Clearing a worksheet removes its readings, baseline and notes, not other profiles or tunings. Invalid entries remain editable but cannot replace a valid baseline.

### Example: a 2 mm gap at fret 8

Tune to your playing pitch. Capo fret 1, hold string 6 at the last fret (22 if your guitar has 22), and check the distance between the metal fret crown and the string underside with a feeler gauge. A 2 mm reading here is not the same as 2 mm of open-string action. Recheck the units (2 mm versus 0.20 mm) and repeat without lifting the string.

If confirmed, compare with a model-specific spec measured the same way. Fender’s Stratocaster guide, for instance, lists 0.20–0.30 mm depending on neck radius. If the maker calls for less relief, follow its instructions to reduce relief with the truss rod, then retune and remeasure. Don’t compensate at the bridge first. If you don’t know the rod type, lack the correct tool, or meet resistance, take it to a technician. The worksheet’s 1 mm repeat-check flag is a conservative measurement check, not a target or a pass/fail factory spec.

## References and community work

- [Fender: Stratocaster setup](https://support.fender.com/hc/en-gb/articles/42584764005019-How-do-I-set-up-my-Stratocaster-guitar-properly): matching relief measurement and reference range.

- [Fender: Telecaster setup](https://support.fender.com/hc/en-us/articles/42584668122011-How-do-I-set-up-my-Telecaster-guitar-properly) and [Haze Guitars: Tele intonation](https://hazeguitars.com/blog/setting-intonation-on-a-tele): measurement points and shared saddles.
- [StewMac: Tune-o-matic](https://www.stewmac.com/video-and-ideas/online-resources/learn-about-guitar-bridge-and-tailpiece-installation-and-repair/tune-o-matic-installation-and-set-up-tips/) and [Taylor: acoustic intonation](https://blog.taylorguitars.com/buyers-resources/guitarology-understanding-acoustic-guitar-intonation): hardware limits.
- [Ondai/guitar-setup](https://github.com/Ondai/guitar-setup#using-it) and [KWONTOBI/guitar-setup-guide](https://github.com/KWONTOBI/guitar-setup-guide#readme): staged checklists, logs and bridge-specific guidance. [Music Stack Exchange](https://music.stackexchange.com/questions/1490/how-to-accurately-intonate-a-3-saddle-telecaster) discusses paired-saddle trade-offs. These are references, not bundled code or images.

## Verification

Run `swift run GuitarTunerChecks` and `python3 Scripts/check-localizations.py`. On each platform, check both locales, small widths and large text. With mic access denied, enter 0.25 mm relief, 4/64 and 3/64 action, save, relaunch, lower one height and verify its negative change. Try opposite and matching offsets on a shared pair. Change bridge, confirm the separate worksheet and switch back. Verify reset confirmation and cancellation. With a real guitar, capture a repeated octave check, save one trial, switch strings and close the tool during capture; check that no stale readings carry over and the tool releases its microphone request.
