import Foundation

/// A fading string can briefly share a window with a ringing string an octave
/// below. Only prefer a measured upper period when there was no new attack.
struct PitchOctaveContinuity: Sendable {
    private var previous: (hz: Double, time: Double, rms: Double, residual: Double)?
    private var run = 0
    private var corrections = 0

    /// Resolve after stabilisation, so a correction cannot affect future
    /// acquisition, gain calibration, or the raw observation.
    mutating func resolve(
        _ stable: StabilizedPitch, at time: Double, sampleRate: Double, detector: PitchDetector
    ) -> StabilizedPitch {
        var result = stable
        let raw = stable.analysis
        guard !stable.isHeld, let hz = stable.frequency, let lag = raw.lag else {
            // Keep an existing hold on the pitch actually displayed, without
            // reviving a missing result or extending the stabiliser's timeout.
            if stable.isHeld, stable.frequency != nil, corrections > 0, let previous {
                result.frequency = previous.hz
                run = 0
            } else {
                self = PitchOctaveContinuity()
            }
            return result
        }
        let continuous = previous.map {
            time > $0.time && time - $0.time <= 1.5 * PitchDetectionConfiguration.liveUpdateInterval
        } ?? false
        // Establish three fresh frames first, then permit no more than
        // two consecutive corrections; persistent octave changes must win.
        if continuous, let prior = previous, run >= 3, corrections < 2,
           abs(NoteMath.cents(from: 2 * hz, to: prior.hz)) <= 45,
           raw.rms <= 1.1 * prior.rms,
           let upper = detector.upperPeriod(near: lag / 2, sampleRate: sampleRate),
           abs(NoteMath.cents(from: upper.hz, to: prior.hz)) <= 45,
           raw.rms * raw.rms * (1 - upper.clarity) <= 2 * prior.residual {
            result.frequency = upper.hz
            result.clarity = upper.clarity
            corrections += 1
        } else {
            corrections = 0
            if continuous, let prior = previous, abs(NoteMath.cents(from: hz, to: prior.hz)) <= 45 {
                run = min(3, run + 1)
            } else {
                run = 1
            }
        }
        // RMS² times the NSDF deficit estimates the energy left unexplained
        // by that period. A sudden rise is evidence for a new string.
        previous = (result.frequency ?? hz, time, raw.rms, raw.rms * raw.rms * (1 - result.clarity))
        return result
    }

    /// A genuine lower string with a weak fundamental often still has
    /// upper odd partials, which the previous note cannot explain.
    static func hasOddOvertones(_ samples: [Float], period: Double) -> Bool {
        guard period >= 20, Double(samples.count) >= 4 * period else { return true }
        typealias V = SIMD4<Double>
        let turn = 2 * Double.pi / Double(samples.count)
        let w = 2 * Double.pi / period
        let dc = V(cos(turn), cos(3 * w), cos(5 * w), cos(7 * w))
        let ds = V(sin(turn), sin(3 * w), sin(5 * w), sin(7 * w))
        var a = V(repeating: 1), b = V.zero
        var x = V.zero, y = V.zero, power = 0.0
        for sample in samples {
            let v = Double(sample) * (1 - a[0])
            power += v * v
            x += a * v
            y += b * v
            (a, b) = (a * dc - b * ds, a * ds + b * dc)
        }
        var energy = x * x + y * y
        energy[0] = 0
        // The Hann window has a noise bandwidth of 1.5 bins. Doubling
        // for the negative frequencies gives 3; veto at 1% of total power.
        return 3 * energy.sum() >= 0.01 * Double(samples.count) * power
    }
}
