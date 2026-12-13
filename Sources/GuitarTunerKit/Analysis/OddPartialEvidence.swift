import Foundation

/// Check an already measured longer period when the second harmonic dominates.
/// A real note one octave higher also repeats at twice its period, but it does
/// not supply a coherent first AND another odd partial of the lower note.
enum OddPartialEvidence {
    static func supports(_ samples: [Float], lag: Double) -> Bool {
        guard lag > 16, Double(samples.count) >= 6 * lag else { return false }
        typealias V = SIMD4<Double>
        let omega = 2 * Double.pi / lag
        let real = V(cos(omega), cos(3 * omega), cos(5 * omega), cos(7 * omega))
        let imag = V(sin(omega), sin(3 * omega), sin(5 * omega), sin(7 * omega))
        let step = 2 * Double.pi / Double(samples.count)
        let dc = cos(step), ds = sin(step)
        var c = 1.0, s = 0.0
        var a = V(repeating: 1), b = V.zero
        var x = V.zero, y = V.zero, leftX = V.zero, leftY = V.zero
        var power = 0.0, carrierX = 0.0, carrierY = 0.0
        for i in samples.indices {
            if i == samples.count / 2 {
                leftX = x
                leftY = y
                x = .zero
                y = .zero
            }
            let v = Double(samples[i])
            let weighted = (1 - c) * v
            power += weighted * v
            // Double-angle identities give the second partial without
            // another oscillator.
            carrierX += weighted * (a[0] * a[0] - b[0] * b[0])
            carrierY += weighted * (2 * a[0] * b[0])
            x += weighted * a
            y += weighted * b
            (a, b) = (a * real - b * imag, a * imag + b * real)
            (c, s) = (c * dc - s * ds, c * ds + s * dc)
        }

        // Cross-power between the halves of a Hann-tapered window rejects
        // isolated transients and energy that changes phase between halves.
        // For a coherent sinusoid each projection has magnitude N*A/4.
        guard power > 0 else { return false }
        let fraction = (leftX * x + leftY * y) * (8 / (Double(samples.count) * power))
        guard fraction[0] >= 0.005 else { return false }
        if max(fraction[2], fraction[3]) >= 0.0016 { return true }
        guard fraction[1] >= 0.0016 else { return false }

        // Gain modulation at half the carrier frequency creates a pair
        // of mirror-image sidebands. These are not independent evidence:
        // z1 * conj(z2) ≈ z2 * conj(z3). Require >10% residual energy.
        let u = leftX + x, v = leftY + y
        let dx = (u[0] - u[1]) * carrierX + (v[0] - v[1]) * carrierY
        let dy = (v[0] + v[1]) * carrierX - (u[0] + u[1]) * carrierY
        let sides = u[0] * u[0] + v[0] * v[0] + u[1] * u[1] + v[1] * v[1]
        return dx * dx + dy * dy > 0.1 * sides * (carrierX * carrierX + carrierY * carrierY)
    }
}
