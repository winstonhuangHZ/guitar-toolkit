import Foundation

/// Offline proposal, not a general polyphonic estimator. Test the suspicious
/// half-register case where the reported fundamental is absent, the upper
/// register forms a family, and a lower *off-grid* tone is materially present.
/// Keep the original readings untouched unless the research build opts in.
enum MultiSourceProbe {
    private static let n = 4096
    private static let fftSize = 2 * n
    private static let hann = (0..<n).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n - 1)) }
    private static let roots: [SIMD2<Double>] = (0..<n).map { i in
        let theta = -Double.pi * Double(i) / Double(n)
        return SIMD2(cos(theta), sin(theta))
    }

    /// Portable spectrum for the pre-EQ replay (including Linux). 2x zero padding
    /// and log-magnitude interpolation; neither increases physical resolution.
    private static func spectrum(_ samples: [Float], rate: Double) -> [(hz: Double, db: Double)] {
        let offset = samples.count - n
        let dc = samples.suffix(n).reduce(0.0) { $0 + Double($1) } / Double(n)
        var data = Array(repeating: SIMD2<Double>.zero, count: fftSize)
        var j = 0
        for i in 0..<n {
            data[j][0] = (Double(samples[offset + i]) - dc) * hann[i]
            var bit = n
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
        }
        var half = 1
        while half < fftSize {
            let stride = n / half
            for base in Swift.stride(from: 0, to: fftSize, by: half * 2) {
                for k in 0..<half {
                    let i = base + k, a = data[i], b = data[i + half], w = roots[k * stride]
                    let z = SIMD2(b.x * w.x - b.y * w.y, b.x * w.y + b.y * w.x)
                    data[i] = a + z
                    data[i + half] = a - z
                }
            }
            half *= 2
        }
        let bin = rate / Double(fftSize)
        let low = max(1, Int(ceil(40 / bin))), high = min(n - 2, Int(3500 / bin))
        var mags = [Double](repeating: 0, count: high + 2)
        var peak = 0.0
        for i in (low - 1)...(high + 1) {
            mags[i] = (data[i] * data[i]).sum()
            if i >= low && i <= high { peak = max(peak, mags[i]) }
        }
        guard peak > 0 else { return [] }
        var peaks = [(hz: Double, db: Double)]()
        for i in low...high where mags[i] >= 0.001 * peak && mags[i] > mags[i - 1] && mags[i] >= mags[i + 1] {
            let left = log(max(mags[i - 1], 1e-25)), middle = log(mags[i]), right = log(max(mags[i + 1], 1e-25))
            let delta = 0.5 * (left - right) / (left + right - 2 * middle)
            peaks.append(((Double(i) + delta) * bin, 10 * log10(mags[i] / peak)))
        }
        return peaks
    }

    /// A genuine string with a weak fundamental can still supply faint
    /// independent upper odd orders. Probe their phase slope rather than
    /// treating spectral leakage from a nearby string as an on-grid partial.
    /// Two aligned orders suffice for a veto; uncertainty leaves the tuner alone.
    private static func weakOddSupport(_ samples: [Float], lowerHz: Double, rate: Double) -> Bool {
        typealias V = SIMD4<Double>
        let omega = 2 * Double.pi * lowerHz / rate
        let dc = V(cos(3 * omega), cos(5 * omega), cos(7 * omega), cos(9 * omega))
        let ds = V(sin(3 * omega), sin(5 * omega), sin(7 * omega), sin(9 * omega))
        var a = V(repeating: 1), b = V.zero, x = V.zero, y = V.zero, dx = V.zero, dy = V.zero
        var power = 0.0
        let offset = samples.count - n
        let mean = samples.suffix(n).reduce(0.0) { $0 + Double($1) } / Double(n)
        for i in 0..<n {
            let v = Double(samples[offset+i]) - mean
            // Squaring the taper trades a wider main lobe for lower leakage
            // from very strong even neighbours at the bottom of the guitar.
            let w = hann[i] * hann[i] * v
            // Derivative of the squared Hann window in units of one DFT bin.
            let d = hann[i] * sin(2 * Double.pi * Double(i) / Double(n - 1)) * v
            power += w * v
            x += a * w; y += b * w
            dx += a * d; dy += b * d
            (a, b) = (a * dc - b * ds, a * ds + b * dc)
        }
        let energy = x * x + y * y
        let drift = x * dy - y * dx
        var witnesses = 0
        for i in 0..<4 where energy[i] > 0.000001875 * Double(n) * power {
            if abs(drift[i]) <= 0.35 * energy[i] { witnesses += 1 }
        }
        return witnesses >= 2
    }

    static func proposal(_ s: StabilizedPitch, samples: [Float], rate: Double) -> Double? {
        guard !s.isHeld, let stable = s.frequency, let raw = s.rawFrequency,
              raw >= 55, raw <= 700, abs(1200 * log2(stable / raw)) <= 45,
              samples.count >= n, rate >= 40000, rate <= 50000 else { return nil }
        let peaks = spectrum(samples, rate: rate)
        var conflict = false
        var support = 0
        var upper: (hz: Double, db: Double)?
        for peak in peaks {
            let ratio = peak.hz / raw
            // A tone lying on the fundamental is not independent evidence.
            // Also reject a supported low-order odd harmonic of this source.
            if abs(ratio - 1) < 0.035 && peak.db >= -16 { return nil }
            if ratio > 0.35 && ratio < 1.7 && abs(ratio - 1) > 0.05 && peak.db > -15 {
                conflict = true
            }
            let h = Int(ratio.rounded())
            guard (2...12).contains(h), abs(ratio - Double(h)) < max(0.035, 0.015 * Double(h)) else { continue }
            if !h.isMultiple(of: 2) {
                if h <= 9 && peak.db >= -25 { return nil }
            } else if peak.db > -20 {
                support |= 1 << h
                if h == 2 && peak.db >= -8 && peak.db > (upper?.db ?? -100) { upper = peak }
            }
        }
        // The output comes from a measured peak, not a hard-coded frequency,
        // doubling the current number, or retaining the preceding note.
        guard conflict, support.nonzeroBitCount >= 2, let upper else { return nil }
        guard !weakOddSupport(samples, lowerHz: 0.5 * upper.hz, rate: rate) else { return nil }
        return upper.hz
    }
}
