// Standalone regression checks for the classifier, with no FFT or audio-device dependency.
// Run from the repository root, using bash (add -use-ld=lld to swiftc on Linux if needed):
//
//   kit=Sources/GuitarTunerKit
//   swiftc -swift-version 6 -parse-as-library \
//     "$kit"/Analysis/{NoteMath,TuningPreset,TuningPreset+Capo,SpectralTransform}.swift \
//     "$kit"/Practice/InstrumentCalculations.swift \
//     "$kit"/Chords/{ChordVoicing,ChordLibrary,ChordQuality,ChordDetector,ChordQualityEvidence,ChromaAnalyzer}.swift \
//     Scripts/benchmarks/ChordQualityEvidenceChecks.swift -o /tmp/chord-quality-checks
//   /tmp/chord-quality-checks
//
// These probes operate on fixed input profiles, not real recordings. A pass must
// not substitute for acoustic testing or for the full GuitarTunerChecks run.

@main
enum ChordQualityEvidenceChecks {
    static func main() {
        let detector = ChordDetector()
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            checks += 1
        }
        for midi in 40...51 {
            // Vary firstMIDINote so that note-array index is not the pitch class.
            let start = midi - 9
            let root = midi % 12
            func profile(_ intervals: [Int: Double]) -> ChromaProfile {
                var notes = [Double](repeating: 0, count: 49)
                var weights = [Double](repeating: 0, count: 12)
                for (interval, strength) in intervals {
                    notes[midi + interval - start] = strength
                    let pc = (root + interval) % 12
                    weights[pc] = max(weights[pc], strength)
                }
                return ChromaProfile(weights: weights, noteStrengths: notes, firstMIDINote: start, isSilent: false)
            }

            let power = [0: 1.0, 7: 0.81, 12: 0.95]
            for (interval, quality) in [(15, ChordQuality.minor), (16, .major)] {
                var notes = power
                notes[interval] = 0.25
                let input = profile(notes)
                let result = detector.detect(input)
                check(result.root?.rawValue == root && result.quality == quality, "weak third at MIDI \(midi)")
                check(result.chroma == input, "the evaluator must still see the unadjusted measurements")
                check(result.confidence < 0.4, "a close contest against power stays tentative")
                check(ChordDetector(minimumScore: 2).detect(input).best == nil, "custom reporting threshold")
                notes[10] = 0.86
                let seventh = detector.detect(profile(notes))
                check(seventh.quality == (quality == .minor ? .minorSeventh : .dominantSeventh),
                      "preserve audible sevenths")
            }

            // Isolate the major template so a competing pitch cannot
            // simply promote an extended chord. An audible foreign note
            // stronger than the third should veto the public name, not
            // erase the underlying diagnostic.
            let majorOnly = ChordDetector(candidateQualities: [.major])
            let clean = profile([0: 1, 7: 0.84, 16: 0.35])
            let quiet = profile([0: 1, 7: 0.84, 16: 0.35, 13: 0.29])
            let mixed = profile([0: 1, 7: 0.84, 16: 0.35, 13: 0.38])
            let tentative = majorOnly.detect(quiet)
            let rejected = majorOnly.detect(mixed)
            check(tentative.root?.rawValue == root, "quiet residual should preserve the name")
            check(tentative.confidence < majorOnly.detect(clean).confidence,
                  "a competing note reduces confidence")
            check(rejected.evidence == .insufficientEvidence && rejected.best == nil,
                  "louder competitor vetoes a weak third")
            check(rejected.leadingCandidate?.root.rawValue == root && rejected.score >= majorOnly.minimumScore,
                  "contradicted winner retained for diagnosis")
            let stricter = ChordDetector(candidateQualities: [.major], soundingThreshold: 0.4)
            check(stricter.detect(mixed).root?.rawValue == root,
                  "only a sounding competitor can veto the name")

            let actualPower = detector.detect(profile(power))
            check(actualPower.root?.rawValue == root && actualPower.quality == .power, "a real fifth")
            check(actualPower.isConfident, "strong unambiguous power chord")
            var overtones = power
            overtones[28] = 0.26
            check(detector.detect(profile(overtones)).quality == .power, "do not promote a fifth partial")
            let pluck = profile([0: 1, 12: 0.68, 19: 0.55, 28: 0.39, 31: 0.32, 34: 0.31])
            check(detector.detect(pluck).evidence == .insufficientEvidence, "one pluck is not a chord")

            let sixth = profile([0: 1.0, 4: 0.96, 7: 0.90, 9: 0.83, 12: 0.87])
            check(detector.detect(sixth).quality == .six, "sixth chord vs relative minor seventh")
            // Without the fifth this is genuinely ambiguous: C-E-A is
            // both a shell of C6 and a first inversion of Am.
            let shell = profile([0: 1.0, 4: 0.96, 9: 0.83, 12: 0.87])
            let ambiguous = detector.detect(shell)
            check(ambiguous.evidence == .tentative, "ambiguous sixth / relative minor")
            let partial = ChromaProfile(weights: sixth.weights, noteStrengths: [1],
                                        firstMIDINote: midi, isSilent: false)
            check(detector.detect(partial).quality == .six, "chroma with only bass metadata")
        }
        print("Passed \(checks) chord quality checks.")
    }
}
