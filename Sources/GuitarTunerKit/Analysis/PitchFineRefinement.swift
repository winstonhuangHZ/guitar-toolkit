import Foundation

/// Stiff strings have progressively sharp upper partials. Their short periods
/// pull the NSDF peak sharp, even when the selected octave is correct.
enum PitchFineRefinement {
    /// Refine only a measured period. Never create a candidate or change clarity.
    /// Five cycles separate the probes; near-perfect periodicity needs no fix.
    static func correctedLag(_ samples: [Float], lag: Double, clarity: Double) -> Double? {
        guard lag >= 24, clarity >= 0.4, clarity < 0.9999 else { return nil }
        let cycles = min(10, Int(Double(samples.count) / lag))
        guard cycles >= 5 else { return nil }

        // Box-average to roughly 48–96 samples per period. Probe four low
        // harmonics together; the fundamental itself can be very weak.
        let step = max(1, Int(lag / 48))
        let count = min(samples.count, Int(Double(cycles) * lag)) / step
        let begin = samples.count - count * step
        let turn = 2 * Double.pi / Double(count)
        let omega = turn * Double(cycles)
        let dc = cos(turn), ds = sin(turn)
        var c = 1.0, s = 0.0, power = 0.0
        typealias V = SIMD4<Double>
        let real = V(cos(2 * omega), cos(3 * omega), cos(4 * omega), cos(5 * omega))
        let imag = V(sin(2 * omega), sin(3 * omega), sin(4 * omega), sin(5 * omega))
        var a = V(repeating: 1), b = V.zero
        var x = V.zero, y = V.zero, dx = V.zero, dy = V.zero
        var i = begin
        var earlyPower = 0.0
        for index in 0..<count {
            var v: Double = 0
            for _ in 0..<step {
                v += Double(samples[i])
                i += 1
            }
            let w = (1 - c) * (1 - c)
            let weighted = w * v
            let derivative = 2 * s * (1 - c) * v
            power += weighted * v
            if index == count / 4 { earlyPower = power }
            x += a * weighted
            y += b * weighted
            dx += a * derivative
            dy += b * derivative
            (a, b) = (a * real - b * imag, a * imag + b * real)
            (c, s) = (c * dc - s * ds, c * ds + s * dc)
        }

        // An onset beginning mid-window can imitate stretch. The first
        // quarter contains ~3.8% of the tapered energy of a steady tone.
        // Require some of that energy and all four partials independently.
        let strength = x * x + y * y
        guard earlyPower > 0.004 * power,
              strength.min() > 0.006 * Double(count) * power else { return nil }

        // Reassigned frequencies: the derivative of the squared Hann taper
        // gives the phase slope at each probe, with no inter-frame history.
        let k = V(2, 3, 4, 5)
        let offset: V = x * dy - y * dx
        let shift: V = offset / (strength * k)
        let measured: V = shift + Double(cycles)
        let ratio: V = measured * (lag / Double(step * count))

        // For a stretched string, (f_k/k)^2 is linear in k^2. Fit the
        // four observations and extrapolate to the first partial (k = 1).
        let squared = ratio * ratio
        let centred = k * k - 13.5 // Mean of 4, 9, 16, 25.
        let slope = (squared * centred).sum() / 249 // Sum of squared offsets.
        let mean = squared.sum() / 4
        let first = mean - 12.5 * slope
        let prediction: V = centred * slope + mean
        let residual: V = squared - prediction
        // Correct only a clear sharp bias across the probes, not a tilt
        // extrapolated from noisy data. Limit the shift to ~9–54 cents.
        guard mean < 0.996, first >= 0.94, first < 0.99, slope > 0, slope < 0.003,
              (residual * residual).max() < 0.00015 else { return nil }
        return lag / first.squareRoot()
    }
}
