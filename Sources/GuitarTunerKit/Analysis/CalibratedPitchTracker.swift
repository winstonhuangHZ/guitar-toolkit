import Foundation

/// Shared by live capture and PCM replay. Calibrates the noise estimator's units from
/// the post-EQ signal, so a quiet microphone need not be treated as a silent microphone.
public struct CalibratedPitchTracker: Sendable {
    public private(set) var noiseFloor: NoiseFloorEstimator
    public private(set) var inputGain: Double = 1
    public private(set) var stabilizer = PitchStabilizer()
    private var octaveContinuity = PitchOctaveContinuity()
    // Presentation only: the stabilizer continues to own acquisition and hold expiry.
    private struct MultiSourceHold: Sendable {
        var anchor: Double
        var displayed: Double
        var rms: Double
        var time: TimeInterval
        var count: Int
    }
    private var multiSourceHold: MultiSourceHold?
    private var quietFrames: [Double] = []
    private var candidate: (hz: Double, first: TimeInterval, last: TimeInterval, count: Int)?

    public init(noiseMultiplier: Double = NoiseFloorEstimator().multiplier) {
        noiseFloor = NoiseFloorEstimator(multiplier: noiseMultiplier)
    }

    public mutating func reset() {
        stabilizer.reset()
        octaveContinuity = PitchOctaveContinuity()
        noiseFloor.reset()
        inputGain = 1
        quietFrames.removeAll(keepingCapacity: true)
        multiSourceHold = nil
        candidate = nil
    }

    public mutating func resetPitch() {
        stabilizer.reset()
        octaveContinuity = PitchOctaveContinuity()
        multiSourceHold = nil
        candidate = nil
    }

    public mutating func setNoiseMultiplier(_ multiplier: Double) {
        noiseFloor.multiplier = min(max(multiplier, 2), 8)
    }

    public mutating func process(
        _ samples: [Float], sampleRate: Double, time: TimeInterval, detector: inout PitchDetector
    ) -> StabilizedPitch {
        let gate = noiseFloor.gate / inputGain
        let isTracking = stabilizer.isTracking
        let clarity = isTracking ? detector.configuration.retentionClarity : detector.configuration.minimumClarity
        var analysis = detector.analyze(
            samples: samples, sampleRate: sampleRate, gate: gate, minimumClarity: clarity,
            retaining: stabilizer.lastStableFrequency, retentionGate: gate * 0.5
        )
        noiseFloor.update(rms: analysis.rms * inputGain, isSignalPresent: analysis.frequency != nil)
        learnInputScale(from: analysis)
        let historicalMinimumGate = noiseFloor.minimumFloor * noiseFloor.multiplier
        if inputGain > 1, analysis.rms < historicalMinimumGate, let frequency = analysis.frequency,
           stabilizer.lastStableFrequency.map({ abs(NoteMath.cents(from: frequency, to: $0)) > 90 }) ?? true {
            if !confirmQuietPitch(frequency, clarity: analysis.clarity, at: time) {
                analysis.frequency = nil
                analysis.lag = nil
            }
        } else {
            candidate = nil
        }
        let stable = stabilizer.process(analysis, at: time)
        var result = octaveContinuity.resolve(stable, at: time, sampleRate: sampleRate, detector: detector)
        if stable.isHeld {
            // Use only a confirmed correction tied to this exact held value.
            // The stabilizer still controls duration, blanking and resets.
            if let hold = multiSourceHold, hold.count >= 2, stable.frequency == hold.anchor {
                result.frequency = hold.displayed
            } else {
                multiSourceHold = nil
            }
            return result
        }

        let priorHold = multiSourceHold
        multiSourceHold = nil
        if let hz = MultiSourceProbe.proposal(result, samples: samples, rate: sampleRate) {
            #if MULTI_SOURCE_ABSTAIN
            result.frequency = nil
            result.clarity = 0
            #else
            if let anchor = stable.frequency {
                let confirms = priorHold.map {
                    time > $0.time && time - $0.time <= 1.5 * PitchDetectionConfiguration.liveUpdateInterval
                        && abs(NoteMath.cents(from: hz, to: $0.displayed)) <= 35
                        && abs(NoteMath.cents(from: anchor, to: $0.anchor)) <= 35
                } ?? false
                multiSourceHold = MultiSourceHold(
                    anchor: anchor, displayed: hz, rms: analysis.rms, time: time,
                    count: confirms ? 2 : 1
                )
            }
            result.frequency = hz
            #endif
        } else if let priorHold, priorHold.count >= 2, let anchor = stable.frequency,
                  time > priorHold.time,
                  time - priorHold.time <= 1.5 * PitchDetectionConfiguration.liveUpdateInterval,
                  abs(NoteMath.cents(from: anchor, to: priorHold.anchor)) <= 35,
                  analysis.rms < priorHold.rms * 0.75 {
            // A sharply fading window can lose its spectral proposal just
            // before the gate closes. Keep only the hold presentation eligible
            // across one such window; never override this fresh observation.
            // Keep the old timestamp so a second unsupported window clears it.
            multiSourceHold = priorHold
            multiSourceHold?.anchor = anchor
        }
        return result
    }

    private mutating func confirmQuietPitch(_ hz: Double, clarity: Double, at time: TimeInterval) -> Bool {
        // The added sensitivity is for ringing notes. Short periodic room bursts can
        // clear an RMS threshold, so in the calibrated band require actual persistence.
        guard clarity >= 0.75 else { candidate = nil; return false }
        if let previous = candidate, time >= previous.last, time - previous.last <= 0.11,
           abs(NoteMath.cents(from: hz, to: previous.hz)) <= 40 {
            let count = previous.count + 1
            if count >= 5 && time - previous.first >= 0.18 {
                candidate = nil
                return true
            }
            candidate = (previous.hz, previous.first, time, count)
        } else {
            candidate = (hz, time, time, 1)
        }
        return false
    }

    private mutating func learnInputScale(from analysis: PitchAnalysis) {
        let reference = noiseFloor.minimumFloor
        guard analysis.frequency == nil, analysis.rms.isFinite,
              analysis.rms > 0, analysis.rms < reference else {
            quietFrames.removeAll(keepingCapacity: true)
            return
        }
        quietFrames.append(analysis.rms)
        guard quietFrames.count == 12 else { return }

        let sorted = quietFrames.sorted()
        quietFrames.removeAll(keepingCapacity: true)
        // Ignore isolated low frames and reject groups that include a decaying note
        // or a transient. Only adapt the input scale when several quiet windows agree.
        let typical = sorted[6]
        guard sorted[9] <= sorted[2] * 2, typical < reference else { return }

        let gain = min(reference / typical, 64)
        guard gain > inputGain * 1.25 else { return }
        inputGain = gain
        noiseFloor = NoiseFloorEstimator(
            initialFloor: max(reference, typical * gain),
            multiplier: noiseFloor.multiplier
        )
    }
}
