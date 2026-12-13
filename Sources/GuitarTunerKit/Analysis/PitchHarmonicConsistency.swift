import Foundation

/// Disambiguate two *measured* octave candidates. A component near the
/// lower frequency may be unrelated to a series of ringing upper partials.
/// Unlike a power-only test, score whether the individual frequencies fit
/// the same slightly stretched harmonic series.
enum PitchHarmonicConsistency {
    private struct Partial {
        let power: Double
        let offset: Double
    }

    static func favoursUpper(_ samples: [Float], lowerLag: Double) -> Bool {
        guard lowerLag >= 32, Double(samples.count) >= 5 * lowerLag else { return false }
        return withUnsafeTemporaryAllocation(of: Partial.self, capacity: 12) { bins in
            guard measure(samples, period: lowerLag, into: bins),
                  bins[1].power >= 0.01 else { return false }
            return score(bins)
        }
    }

    private static func score(_ partials: UnsafeMutableBufferPointer<Partial>) -> Bool {
        // Even orders are common to both candidate grids. Fit their relative
        // detuning to a + b*k², the small-stretch approximation to the
        // stiff-string law. Cap the weight of any one dominant partial.
        var anchor = 1
        for i in [3, 5] where partials[i].power > partials[anchor].power { anchor = i }
        let centre = partials[anchor].offset
        var total = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0
        for i in stride(from: 1, to: 12, by: 2) {
            let x = Double((i + 1) * (i + 1))
            let p = partials[i]
            guard p.power > 0.001, abs(p.offset - centre) < 11 + 0.22 * x else { continue }
            let w = min(p.power * 100, 1)
            total += w
            sx += w * x
            sy += w * p.offset
            sxx += w * x * x
            sxy += w * x * p.offset
        }
        let determinant = total * sxx - sx * sx
        guard determinant > 1e-6 else { return false }
        let stretch = min(0.28, max(0, (total * sxy - sx * sy) / determinant))
        let intercept = (sy - stretch * sx) / total

        // Require the upper fundamental and at least one of its overtones.
        // A coherent odd order supports the lower note, even when quiet.
        // Off-grid clutter counts against coverage, never as positive evidence.
        var upperPower = 0.0, lowerOnly = 0.0, supported = 0
        for i in partials.indices {
            let k = Double(i + 1)
            let p = partials[i]
            let error = abs(p.offset - (intercept + stretch * k * k))
            guard error < 8 + 6 / k else {
                if i == 1 { return false }
                continue
            }
            if i.isMultiple(of: 2) {
                lowerOnly += p.power
            } else {
                upperPower += p.power
                if p.power > 0.004 { supported += 1 }
            }
        }
        return supported >= 2 && upperPower >= 0.60 && lowerOnly < 0.0007
    }

    /// Hann projection and its derivative in groups of four. The phase
    /// derivative estimates partial frequency between grid points. Bound
    /// each sweep to 12 periods at ~48–96 samples/period, box-averaging
    /// before decimation. No frame history or FFT scratch storage.
    private static func measure(
        _ samples: [Float], period: Double, into bins: UnsafeMutableBufferPointer<Partial>
    ) -> Bool {
        typealias V = SIMD4<Double>
        let cycles = min(12, Int(Double(samples.count) / period))
        let step = max(1, Int(period / 48))
        let n = min(samples.count, Int(Double(cycles) * period)) / step
        let turn = 2 * Double.pi / Double(n)
        let dc = cos(turn), ds = sin(turn)
        let omega = turn * Double(cycles)
        for base in stride(from: 0, to: 12, by: 4) {
            let k = V(1, 2, 3, 4) + Double(base)
            let w = k * omega
            let re = V(cos(w[0]), cos(w[1]), cos(w[2]), cos(w[3]))
            let im = V(sin(w[0]), sin(w[1]), sin(w[2]), sin(w[3]))
            var c = 1.0, s = 0.0, power = 0.0
            var a = V(repeating: 1), b = V.zero
            var x = V.zero, y = V.zero, dx = V.zero, dy = V.zero
            var index = samples.count - step * n
            for _ in 0..<n {
                var v = 0.0
                for _ in 0..<step {
                    v += Double(samples[index])
                    index += 1
                }
                let weighted = (1 - c) * v
                power += weighted * v
                x += a * weighted
                y += b * weighted
                dx += a * (v * s)
                dy += b * (v * s)
                (a, b) = (a * re - b * im, a * im + b * re)
                (c, s) = (c * dc - s * ds, c * ds + s * dc)
            }
            guard power > 0 else { return false }
            let energy = x * x + y * y
            let phase = x * dy - y * dx
            for i in 0..<4 {
                let weight = 2 * energy[i] / (Double(n) * power)
                let offset = phase[i] / max(1e-20, energy[i] * k[i])
                let ratio = (Double(cycles) + offset) * period / Double(n * step)
                // 1200/ln(2) converts small fractional offsets to cents.
                bins[base + i] = Partial(power: weight, offset: (ratio - 1) * 1731.234)
            }
        }
        return true
    }
}
