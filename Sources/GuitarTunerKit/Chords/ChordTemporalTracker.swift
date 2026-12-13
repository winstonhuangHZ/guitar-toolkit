import Foundation

/// Causal tie-breaker for the listening card, not a practice judge. It never fills
/// a blank. A single ambiguous frame may favour a still-supported chord, but the
/// adjusted result cannot vote again on the next frame.
public struct ChordTemporalTracker: Sendable {
    /// At 10 Hz, allow capture jitter but not a skipped analysis.
    public static let maximumGap: TimeInterval = 0.175

    private let detector: ChordDetector
    private var previous: ChordDetection?
    private var previousTime: TimeInterval = 0

    public init(detector: ChordDetector = ChordDetector()) {
        self.detector = detector
    }

    public mutating func reset() {
        previous = nil
    }

    public mutating func update(_ raw: ChordDetection, at time: TimeInterval) -> ChordDetection {
        guard time.isFinite, previous == nil || time > previousTime,
              !raw.chroma.isSilent, let winner = raw.best else {
            reset()
            return raw
        }

        let prior = previous
        let gap = time - previousTime
        previous = raw
        previousTime = time
        guard gap <= Self.maximumGap, let prior, let old = prior.best,
              old.id != winner.id,
              let index = raw.candidates.firstIndex(where: { $0.id == old.id }),
              raw.candidates[index].score >= detector.minimumScore else { return raw }

        // Compete on the same two hypotheses across adjacent frames. A dyad
        // says little about a third that may still be arriving during a strum.
        let rival = prior.candidates.first { $0.id == winner.id }?.score ?? detector.minimumScore
        let weight = old.quality == .power ? 0.25 : 1.0
        let bonus = min(detector.decisiveMargin, weight * (old.score - rival))
        guard raw.candidates[index].score + bonus > winner.score else { return raw }

        // Do not cross a new attack or infer a missing third from history.
        var shared = 0
        for pc in 0..<ChromaProfile.pitchClassCount {
            let now = raw.chroma.weight(ofPitchClass: pc)
            let then = prior.chroma.weight(ofPitchClass: pc)
            if then < detector.soundingThreshold {
                if now >= detector.presenceSaturation { return raw }
            } else if now >= detector.soundingThreshold {
                shared += 1
            }
        }
        let defining = old.quality.definingPitchClasses(abovePitchClass: old.root.rawValue)
        guard shared >= 2, defining.allSatisfy({ raw.chroma.weight(ofPitchClass: $0) >= 0.2 }) else {
            return raw
        }

        // The live card gets an explicitly tentative temporal ranking. Preserve
        // the raw chroma and never advertise confidence from the previous frame.
        reset()
        var display = raw
        var supported = display.candidates.remove(at: index)
        supported.score += bonus
        display.candidates.insert(supported, at: 0)
        display.score = supported.score
        display.confidence = 0
        display.evidence = .tentative
        return display
    }
}
