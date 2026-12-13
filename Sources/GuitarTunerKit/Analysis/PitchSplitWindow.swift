import Foundation

/// Challenge a plausible octave pair only when the full-frame NSDF has measured
/// both periods. The lower string may be a resonance unrelated to the upper note.
enum PitchSplitWindow {
    private typealias V = SIMD8<Double>
    private struct Band {
        let power: V
        let x: V
        let y: V
    }

    /// A short spectrum at either end of the existing buffer: no extra capture
    /// time. Compare 1x and 2x evolution; treat strong odd overtones as a veto.
    static func prefersUpper(_ samples: [Float], period: Double) -> Bool {
        guard period >= 32 else { return false }
        let cycles = min(6, Int(Double(samples.count / 2) / period))
        guard cycles >= 3 else { return false }
        let step = max(1, Int(period / 64))
        let count = Int(Double(cycles) * period) / step
        let span = count * step
        let turn = 2 * Double.pi / Double(count)
        let angle = turn * Double(cycles)
        let dc = cos(turn), ds = sin(turn)
        var re = V.zero, im = V.zero
        for k in 0..<8 {
            re[k] = cos(angle * Double(k + 1))
            im[k] = sin(angle * Double(k + 1))
        }
        func probe(_ start: Int) -> Band {
            var a = V(repeating: 1), b = V.zero, x = V.zero, y = V.zero
            var c = 1.0, s = 0.0
            var j = start
            for _ in 0..<count {
                var sample = 0.0
                for _ in 0..<step {
                    sample += Double(samples[j])
                    j += 1
                }
                let v = sample * (1 - c)
                x += a * v
                y += b * v
                (a, b) = (a * re - b * im, a * im + b * re)
                (c, s) = (c * dc - s * ds, c * ds + s * dc)
            }
            return Band(power: x * x + y * y, x: x, y: y)
        }
        let left = probe(0)
        let right = probe(samples.count - span)
        let power = left.power + right.power
        let total = power.sum()
        let tail = right.power.sum()
        guard total > 0, tail > 0.15 * total, tail < 0.8 * total,
              power[1] > 0.20 * total, power[0] < 0.32 * total,
              power[3] + power[5] + power[7] > 0.015 * total,
              power[2] + power[4] + power[6] < 0.003 * total else { return false }

        // Two independently decaying components can exchange dominance. A
        // single string's fundamental and its first harmonic usually cannot.
        let difference = abs(right.power[0] / max(power[0], 1e-15) - right.power[1] / power[1])
        if difference > 0.20 { return true }

        // Subtract the inter-block carrier rotation. Phase drift shared at
        // twice the rate is a tuning offset or vibrato, not a second string.
        let rotation = 2 * Double.pi * Double(samples.count - span) / period
        func drift(_ i: Int) -> Double {
            let real = left.x[i] * right.x[i] + left.y[i] * right.y[i]
            let imag = left.y[i] * right.x[i] - left.x[i] * right.y[i]
            return (atan2(imag, real) - rotation * Double(i + 1)).remainder(dividingBy: 2 * .pi)
        }
        let upper = drift(1)
        return abs(upper) < 1.25 && abs(drift(0) - 0.5 * upper) > 0.85
    }
}
