import GuitarTunerKit

/// Isolate temporal behaviour from future changes to raw template scores.
func runChordTemporalChecks(_ runner: CheckRunner) {
    runner.group("Chord display continuity")
    var profile = ChromaProfile(isSilent: false)
    for pc in [0, 4, 7] { profile.weights[pc] = 1 }
    let detector = ChordDetector()
    guard var major = detector.detect(profile).best else {
        runner.expect(false, "a full C triad must have a candidate")
        return
    }
    major.id = "0-major"
    major.root = .c
    major.quality = .major
    major.name = "C"
    major.score = 0.95
    var power = major
    power.id = "0-power"
    power.name = "C5"
    power.quality = .power
    power.score = 0.8
    let anchor = ChordDetection(candidates: [major, power], chroma: profile,
                                score: major.score, confidence: 0.8, evidence: .probable)
    profile.weights[4] = 0.25
    major.score = 0.77
    let weak = ChordDetection(candidates: [power, major], chroma: profile,
                              score: power.score, confidence: 0.1, evidence: .tentative)
    var tracker = ChordTemporalTracker()
    runner.equal(tracker.update(anchor, at: 0), anchor, "first frame is not delayed")
    let adjusted = tracker.update(weak, at: 0.1)
    runner.equal(adjusted.name, anchor.name, "a brief weak third does not flash C5")
    runner.equal(adjusted.evidence, .tentative, "temporal tie-break never implies a confident chord")
    runner.equal(adjusted.chroma, weak.chroma, "no historical tones injected into practice")
    runner.equal(tracker.update(weak, at: 0.2), weak, "a second C5 wins without accumulated inertia")

    func afterAnchor(_ next: ChordDetection, at time: Double = 0.1) -> ChordDetection {
        tracker.reset()
        _ = tracker.update(anchor, at: 0)
        return tracker.update(next, at: time)
    }
    var changed = weak
    changed.chroma.weights[4] = 0
    runner.equal(afterAnchor(changed), changed, "no third means no inferred major")
    changed = weak
    changed.chroma.weights[3] = 1
    runner.equal(afterAnchor(changed), changed, "a fresh minor third breaks the tie immediately")
    changed = weak
    changed.candidates[1].score = detector.minimumScore - 0.01
    runner.equal(afterAnchor(changed), changed, "no promotion from below the reporting threshold")
    for gap in [0, -0.1, 0.2, .infinity, .nan] {
        runner.equal(afterAnchor(weak, at: gap), weak, "discontinuous or stale clock: \(gap)")
    }
    _ = afterAnchor(anchor, at: 0)
    runner.equal(tracker.update(weak, at: 0.1), weak, "a duplicate cannot seed a new vote")
    profile.weights[4] = 0
    profile.weights[7] = 0
    for barrier in [ChordDetection.none, detector.detect(profile)] {
        runner.equal(afterAnchor(barrier), barrier, "a mute or isolated note cannot borrow a name")
        runner.equal(tracker.update(weak, at: 0.2), weak, "history cleared at signal boundary")
    }
    _ = tracker.update(anchor, at: 1)
    tracker.reset()
    runner.equal(tracker.update(weak, at: 1.1), weak, "explicit route or tuning reset")
}
