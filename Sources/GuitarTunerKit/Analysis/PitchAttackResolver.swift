import Foundation

/// A strum may change pitch before it raises the overall level. Compare the two
/// observed periods on only the trailing part of the capture; a genuinely new
/// period should explain that audio better than the old median does.
struct PitchAttackResolver: Sendable {
    private var lastCorrection: Double?

    mutating func resolve(
        _ pitch: StabilizedPitch, samples: [Float], sampleRate: Double
    ) -> StabilizedPitch {
        var result = pitch
        if pitch.isHeld, pitch.frequency != nil, let lastCorrection {
            // Hold the value actually shown. Never start or extend a hold.
            result.frequency = lastCorrection
            return result
        }
        lastCorrection = nil
        guard !pitch.isHeld, pitch.clarity >= 0.6,
              let raw = pitch.rawFrequency, let filtered = pitch.frequency,
              raw > 0, filtered > 0, raw.isFinite, filtered.isFinite,
              (40...250).contains(abs(NoteMath.cents(from: raw, to: filtered))),
              sampleRate.isFinite, (8_000...192_000).contains(sampleRate) else { return pitch }

        // Never reinterpret an octave decision or an unvoiced frame as a new
        // note. The raw estimate must independently pass a short-window test.
        let count = Int((sampleRate * 0.04).rounded())
        guard samples.count >= count,
              min(raw, filtered) >= sampleRate * 2 / Double(count) else { return pitch }
        let lo = samples.count - count
        var sum = 0.0
        for i in lo..<samples.count { sum += Double(samples[i]) }
        let mean = sum / Double(count)
        func support(_ hz: Double) -> Double {
            let lag = Int((sampleRate / hz).rounded())
            var power = 0.0, residual = 0.0
            for i in (lo + lag)..<samples.count {
                let a = Double(samples[i]) - mean
                let b = Double(samples[i - lag]) - mean
                power += a * a + b * b
                residual += (a - b) * (a - b)
            }
            return power > 1e-12 ? 1 - residual / power : 0
        }
        let now = support(raw)
        guard now >= 0.8, now - support(filtered) >= 0.1 else { return pitch }
        result.frequency = raw
        lastCorrection = raw
        return result
    }
}
