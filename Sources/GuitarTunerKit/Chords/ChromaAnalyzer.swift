import Foundation

/// Twelve-bin pitch-class profile of the current audio, plus the per-note strengths it
/// was built from.
///
/// `noteStrengths` covers `firstMIDINote...lastMIDINote`; it is what lets the chord
/// evaluator say *which* note of a shape is missing rather than only "the chroma vector
/// looks wrong".
public struct ChromaProfile: Sendable, Equatable {
    public static let pitchClassCount = 12

    /// Pitch-class weights, normalised so the strongest bin is 1 (all zero when silent).
    public var weights: [Double]
    /// Per-note strengths for `firstMIDINote...lastMIDINote`, normalised the same way.
    public var noteStrengths: [Double]
    public var firstMIDINote: Int
    public var isSilent: Bool

    public init(
        weights: [Double] = [Double](repeating: 0, count: ChromaProfile.pitchClassCount),
        noteStrengths: [Double] = [],
        firstMIDINote: Int = ChromaAnalyzer.defaultFirstMIDINote,
        isSilent: Bool = true
    ) {
        self.weights = weights
        self.noteStrengths = noteStrengths
        self.firstMIDINote = firstMIDINote
        self.isSilent = isSilent
    }

    public static let silent = ChromaProfile()

    public func weight(ofPitchClass pitchClass: Int) -> Double {
        let index = ((pitchClass % 12) + 12) % 12
        guard index < weights.count else { return 0 }
        return weights[index]
    }

    public func strength(ofMIDINote midiNumber: Int) -> Double {
        let index = midiNumber - firstMIDINote
        guard index >= 0, index < noteStrengths.count else { return 0 }
        return noteStrengths[index]
    }

    /// Strongest pitch of the chord's bass register — used to break ties between chords
    /// that share a pitch-class set (C6 and Am7 are the same notes in a different order).
    public func bassWeight(ofPitchClass pitchClass: Int, belowMIDINote limit: Int) -> Double {
        let target = ((pitchClass % 12) + 12) % 12
        var best = 0.0
        for (index, strength) in noteStrengths.enumerated() {
            let (midi, overflow) = firstMIDINote.addingReportingOverflow(index)
            guard !overflow, midi <= limit else { break }
            guard ((midi % 12) + 12) % 12 == target else { continue }
            best = max(best, strength)
        }
        return best
    }

    /// Pitch class of the lowest note that is actually sounding. Asus2 and Esus4 are the
    /// same three notes, and this is what tells them apart.
    public func bassPitchClass(above threshold: Double) -> Int? {
        for index in noteStrengths.indices where noteStrengths[index] >= threshold {
            return ((firstMIDINote + index) % 12 + 12) % 12
        }
        return nil
    }

    public var strongestPitchClass: Int? {
        guard let index = weights.indices.max(by: { weights[$0] < weights[$1] }), weights[index] > 0 else {
            return nil
        }
        return index
    }

    /// Pitch classes above `threshold`, strongest first.
    public func soundingPitchClasses(above threshold: Double) -> [Int] {
        weights.indices
            .filter { weights[$0] >= threshold }
            .sorted { weights[$0] > weights[$1] }
    }
}

/// Turns an audio window into a `ChromaProfile`.
///
/// Assign each local spectral maximum to at most one note per harmonic, rather than
/// sampling the same broad FFT lobe for multiple neighbouring strings. A note needs
/// a fundamental of its own. Its upper partials can reinforce it, but a strong low
/// string is also evidence *against* counting its overtones as separate notes.
public final class ChromaAnalyzer: @unchecked Sendable {
    public static let defaultFirstMIDINote = 36   // C2
    public static let defaultLastMIDINote = 84    // C6
    /// Chord shapes can use frets above the open strings. Fifteen frets above the highest
    /// string covers the common neck range while keeping the per-frame note count bounded.
    public static let chordFretHeadroom = 15

    /// MIDI range that contains the instrument's open strings and the practical fretted
    /// range above them. Low tunings extend the lower edge instead of silently beginning
    /// at C2; standard guitar and most high instruments retain the original range.
    public static func midiRange(
        for preset: TuningPreset,
        capoFret: Int = 0
    ) -> ClosedRange<Int> {
        let strings = preset.strings(capoFret: capoFret)
        guard let lowest = strings.map(\.midiNumber).min(),
              let highest = strings.map(\.midiNumber).max() else {
            return defaultFirstMIDINote...defaultLastMIDINote
        }
        let first = min(defaultFirstMIDINote, lowest)
        let last = min(96, max(defaultLastMIDINote, highest + chordFretHeadroom))
        return first...last
    }

    /// Number of partials, including the fundamental. Bounded to 1...12 per frame.
    public var harmonicCount: Int = 5
    /// An upper partial contributes full support at this fraction of the fundamental.
    public var harmonicPresenceRatio: Double = 0.18
    public var maximumWindowSize: Int = 8192
    public var firstMIDINote: Int = ChromaAnalyzer.defaultFirstMIDINote
    public var lastMIDINote: Int = ChromaAnalyzer.defaultLastMIDINote
    /// Must match the tuner's reference so the chroma lines up with the played pitch.
    public var referencePitch: Double = NoteMath.defaultReferencePitch
    /// Chroma weight at or above which a pitch class counts as sounding.
    public var soundingThreshold: Double = 0.3
    /// Peak magnitude (≈ full scale) below which the frame is treated as silence.
    public var silenceMagnitude: Double = 0.0006

    private let spectral = SpectralTransform()

    private static let partialOffsets = (1...12).map { 12 * log2(Double($0)) }
    // Non-octave overtones 3, 5, 6, 7, 9 and 10 as semitone distances.
    private static let overtoneGaps = [19, 28, 31, 34, 38, 40]

    public init() {}

    /// Low notes need a longer FFT for neighbouring semitones to occupy separate bins.
    /// Keep the original 8192-point window for the normal guitar range, then extend only
    /// when the selected tuning reaches below C2. The chord card updates at 10 Hz, so this
    /// trades some low-bass latency for usable pitch-class separation without making every
    /// standard-tuning frame more expensive.
    public var recommendedWindowSize: Int {
        Self.recommendedWindowSize(forFirstMIDINote: firstMIDINote)
    }

    public static func recommendedWindowSize(forFirstMIDINote firstMIDINote: Int) -> Int {
        if firstMIDINote <= 32 { return 32768 }
        if firstMIDINote < defaultFirstMIDINote { return 16384 }
        return 8192
    }

    public func configure(for preset: TuningPreset, capoFret: Int, referencePitch: Double) {
        let range = Self.midiRange(for: preset, capoFret: capoFret)
        firstMIDINote = range.lowerBound
        lastMIDINote = range.upperBound
        maximumWindowSize = max(8192, recommendedWindowSize)
        self.referencePitch = referencePitch
    }

    public func analyze(samples: [Float], sampleRate: Double) -> ChromaProfile {
        guard sampleRate.isFinite, sampleRate > 0, samples.count >= 1024,
              referencePitch.isFinite, referencePitch > 0 else { return .silent }

        let size = SpectralTransform.preferredSize(
            for: min(samples.count, maximumWindowSize),
            maximum: maximumWindowSize
        )
        guard size >= 512 else { return .silent }
        let magnitudes = spectral.transform(samples: samples, requestedSize: size)
        guard !magnitudes.isEmpty else { return .silent }

        let noteCount = max(0, lastMIDINote - firstMIDINote + 1)
        guard noteCount > 0 else { return .silent }

        let count = min(Self.partialOffsets.count, max(1, harmonicCount))
        let binHz = sampleRate / Double(size)
        let topHz = NoteMath.frequency(
            midiNumber: Double(lastMIDINote) + 0.5, referencePitch: referencePitch
        ) * Double(count)
        guard binHz > 0, topHz > 0 else { return .silent }
        // Keep one neighbour on each side for Hann peak interpolation.
        let end = min(Int(min(topHz / binHz + 1, Double(magnitudes.count))), magnitudes.count - 1)
        guard end > 2 else { return .silent }
        let peak = Double(magnitudes[1..<end].max() ?? 0)
        // Hann coherent gain 0.5 and the mirrored negative frequency give the factor 4.
        let amplitudeScale = 4 / Double(size)
        guard peak.isFinite, peak * amplitudeScale > silenceMagnitude else { return .silent }

        // One small, flat note × partial table. Ignore sidelobes below about -36 dB.
        var partials = [Double](repeating: 0, count: noteCount * count)
        var energy = 0.0
        for bin in 1..<end {
            let amplitude = Double(magnitudes[bin])
            energy += amplitude * amplitude
            guard amplitude > peak * 0.015 else { continue }
            let left = Double(magnitudes[bin - 1])
            let right = Double(magnitudes[bin + 1])
            guard amplitude > left, amplitude >= right else { continue }

            // Three-bin interpolation for a Hann window. For example, E2 at 48 kHz is
            // between bins 14 and 15: rounding the bin first would misplace its pitch.
            let shift = 2 * (right - left) / (left + right + 2 * amplitude)
            let frequency = (Double(bin) + shift) * binHz
            guard let pitch = NoteMath.midiNumber(forFrequency: frequency, referencePitch: referencePitch)
            else { continue }
            let midi = pitch - Double(firstMIDINote)
            guard midi.isFinite, midi >= -0.5, midi < Double(noteCount) + Self.partialOffsets[count - 1]
            else { continue }
            for h in 0..<count {
                let exact = midi - Self.partialOffsets[h]
                let note = Int(exact.rounded())
                guard note >= 0, note < noteCount else { continue }
                // Full weight within 30 cents, taper to zero at the semitone boundary.
                let deviation = abs(exact - Double(note))
                let strength = amplitude * min(1, max(0, (0.5 - deviation) * 5))
                let slot = note * count + h
                partials[slot] = max(partials[slot], strength)
            }
        }
        // No peak carries even 1% of the energy: do not normalise a broadband floor.
        guard energy < 100 * peak * peak else { return .silent }

        var noteStrengths = [Double](repeating: 0, count: noteCount)
        var peakMagnitude = 0.0
        for note in 0..<noteCount {
            let base = note * count
            let fundamental = partials[base]
            guard fundamental > 0 else { continue }
            var sum = 0.0
            var support = 0.0
            for h in 1..<count {
                // A shared overtone cannot contribute more than this note's own peak.
                let amplitude = partials[base + h]
                sum += min(fundamental, amplitude)
                support += min(1, amplitude / max(1e-9, harmonicPresenceRatio * fundamental))
            }
            let completeness = count == 1 ? 1 : support / Double(count - 1)
            // Soft support preserves a quiet or decaying third after its partials fade.
            var strength = (fundamental + sum) * (0.32 + 0.68 * completeness)
            for gap in Self.overtoneGaps where note >= gap {
                let lower = noteStrengths[note - gap]
                guard lower > 0.55 * strength else { continue }
                // A fretted note a twelfth up can genuinely coincide with partial 3.
                // Keep it only with its own strong peak and a nearly complete series.
                let independentTwelfth = gap == 19 && strength > 0.70 * lower
                    && completeness > 0.83 && fundamental > partials[(note - gap) * count]
                if !independentTwelfth {
                    strength *= 0.04
                    break
                }
            }
            noteStrengths[note] = strength
            peakMagnitude = max(peakMagnitude, strength)
        }
        guard peakMagnitude * amplitudeScale > silenceMagnitude else { return .silent }

        // Compress the dynamic range only *after* masking. Take the strongest note
        // per pitch class so octave doublings don't drown out a single quiet string.
        var weights = [Double](repeating: 0, count: ChromaProfile.pitchClassCount)
        for index in noteStrengths.indices {
            let strength = pow(noteStrengths[index] / peakMagnitude, 0.63)
            noteStrengths[index] = strength
            let pitchClass = ((firstMIDINote + index) % 12 + 12) % 12
            weights[pitchClass] = max(weights[pitchClass], strength)
        }
        return ChromaProfile(
            weights: weights,
            noteStrengths: noteStrengths,
            firstMIDINote: firstMIDINote,
            isSilent: false
        )
    }
}
