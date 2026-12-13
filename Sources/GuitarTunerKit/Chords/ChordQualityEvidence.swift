/// Keep the octave information until we have decided whether there is more
/// than one source. Folding a pluck's third partial (+19 semitones) too early
/// turns it into an apparently independent fifth.
struct ChordQualityEvidence {
    private(set) var independent = [Double](repeating: 0, count: 12)
    private(set) var local = [Double](repeating: 0, count: 12)
    private(set) var prominent = [Double](repeating: 0, count: 12)
    private(set) var bass: Int?
    let background: Double

    init?(_ profile: ChromaProfile, bassThreshold: Double) {
        let notes = profile.noteStrengths
        guard !notes.isEmpty, profile.weights.count == 12 else { return nil }
        let ordered = profile.weights.sorted()
        background = (ordered[5] + ordered[6]) * 0.5

        let start = (profile.firstMIDINote % 12 + 12) % 12
        var folded = [Double](repeating: 0, count: 12)
        func neighbour(_ index: Int) -> Double {
            notes.indices.contains(index) ? notes[index] : 0
        }
        func isPeak(_ index: Int) -> Bool {
            notes[index] > max(neighbour(index - 1), neighbour(index + 1))
        }
        for index in notes.indices {
            let pitchClass = (start + index) % 12
            let strength = notes[index]
            folded[pitchClass] = max(folded[pitchClass], strength)
            guard isPeak(index) else { continue }
            local[pitchClass] = max(local[pitchClass], strength)
            // The 3rd, 5th, 6th and 7th partials add other pitch classes.
            // Don't reject a high string just because a much quieter one
            // happens to be a harmonic parent.
            let likelyPartial = [19, 28, 31, 34].contains { gap in
                index >= gap && notes[index - gap] >= 0.65 * strength && isPeak(index - gap)
            }
            if !likelyPartial {
                independent[pitchClass] = max(independent[pitchClass], strength)
                if bass == nil && strength >= bassThreshold { bass = pitchClass }
                let neighbourPeak = max(neighbour(index - 1), neighbour(index + 1))
                if strength > 1.12 * neighbourPeak {
                    prominent[pitchClass] = max(prominent[pitchClass], strength - background)
                }
            }
        }
        // Public callers may supply a pitch-class vector and only bass
        // metadata (or no per-note data at all). Keep template-only behaviour
        // in that case; we cannot infer missing peaks from an incomplete list.
        guard folded == profile.weights else { return nil }
    }

    func hasSeparateTones(minimum: Int, threshold: Double) -> Bool {
        let floor = max(threshold, 2.25 * background)
        return independent.filter { $0 >= floor }.count >= minimum
    }

    /// A doubled root can easily be three times as strong as the lone
    /// third. Compress only peaks that stand out in their own register.
    /// Energy in a semitone shoulder still counts, but less than a peak
    /// with a series of its own. Neither adjustment changes the actual
    /// measurements returned to the practice evaluator.
    func scoringProfile(_ profile: ChromaProfile) -> ChromaProfile {
        var result = profile
        for pc in 0..<12 {
            result.weights[pc] = max(profile.weights[pc], 1.5 * prominent[pc])
        }
        return result
    }

    func adjustment(root: Int, quality: ChordQuality, saturation: Double, complexity: Double) -> Double {
        // Avoid choosing an absent root just to explain two upper voices.
        let penalty = max(0, 0.2 - independent[root]) * 0.3
        guard quality == .major || quality == .minor else { return -penalty }

        // A complete triad is stronger evidence than a dyad plus a weak
        // extension. Leave clear extensions and inversion ties alone (e.g.
        // C6 with omitted fifth is also an Am triad).
        let third = prominent[(root + (quality == .major ? 4 : 3)) % 12]
        let fifth = independent[(root + 7) % 12]
        guard third > 0, fifth > 0, bass == root || third < saturation else { return -penalty }
        let extensionPeak = [2, 9, 10, 11].map { independent[(root + $0) % 12] }.max() ?? 0
        guard extensionPeak < saturation else { return -penalty }
        let strength = min(1, third / 0.25, fifth / 0.30)
        return 2 * complexity * strength - penalty
    }

    func confidenceScale(root: Int, quality: ChordQuality, saturation: Double) -> Double {
        // A power chord can have a wide margin simply because its third
        // dropped out. Require both notes to be especially clear for
        // that two-note explanation to be considered probable.
        let tones = quality.definingPitchClasses(abovePitchClass: root)
        let weakest = tones.map { independent[$0] }.min() ?? 0
        let target = quality == .power ? 2 * saturation : saturation
        return min(1, weakest / max(target, 1e-6))
    }
}
