/// A true lower register has an alternating component that repeats in
/// phase across successive pairs of short cycles. Test it in the waveform
/// itself, without harmonic templates, learned note ranges or track history.
enum CycleEquality {
    static func canDiscardAlternateCycles(_ samples: [Float], period: Double) -> Bool {
        let count = Int(Double(samples.count - 1) / period)
        guard count >= 6 else { return false }
        let half = count / 2
        let start = (Double(samples.count - 1) - Double(count) * period) / 2
        var energy = 0.0, alternating = 0.0, coherent = 0.0
        var commonCross = 0.0, alternateCross = 0.0

        @inline(__always)
        func at(_ time: Double) -> Double {
            let i = Int(time)
            return Double(samples[i]) + (time - Double(i)) * Double(samples[i + 1] - samples[i])
        }
        // Integrate the sum and difference of the two halves of each
        // long period. At equal phases, common repeats add and a genuine
        // alternating pattern survives subtraction. The coherent energy
        // is the squared mean across all complete periods.
        for phase in 0..<32 {
            var left = 0.0, right = 0.0, a = 0.0, b = 0.0, mean = 0.0
            var t = start + Double(phase) * period / 64
            for cycle in 0..<count {
                let x = at(t)
                let y = at(t + 0.5 * period)
                let u = x + y, v = x - y
                energy += u * u + v * v
                alternating += v * v
                mean += v
                if cycle < half {
                    left += u
                    a += v
                } else if cycle >= count - half {
                    right += u
                    b += v
                }
                t += period
            }
            commonCross += left * right
            alternateCross += a * b
            coherent += mean * mean
        }
        // Compare disjoint phase templates from opposite ends. Require
        // substantial repeatable short-cycle energy, very little coherent
        // alternation and no stable residual in the end-to-end comparison.
        let scale = energy * Double(half * half) / Double(count)
        return scale > 0 && commonCross >= 0.5 * scale
            && alternateCross <= 0.004 * scale
            && coherent <= Double(count) * min(0.02 * energy, 0.25 * alternating)
    }
}
