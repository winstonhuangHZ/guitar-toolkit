import Foundation

/// Autocorrelation pitch detector built on the normalised square difference function
/// (NSDF) with McLeod peak picking.
///
/// Why NSDF instead of a plain autocorrelation: dividing the correlation by the summed
/// energy of both windows normalises the result to 0...1, which makes a single clarity
/// threshold meaningful across dynamics and gives the UI an honest confidence value.
///
/// Why MPM peak picking instead of "take the tallest peak": the tallest NSDF peak is
/// often at 2x or 3x the true period. MPM takes the *first* peak that reaches
/// `peakSelectionRatio` of the tallest peak, which removes most octave errors on
/// guitar. A strong second harmonic can still pass that rule at half a period;
/// check whether the signal repeats substantially better after two such cycles.
public struct PitchDetector: Sendable {
    public var configuration: PitchDetectionConfiguration

    private var window: [Float] = []
    private var cumulativeEnergy: [Float] = []
    private var nsdf: [Float] = []
    private var peaks: [(index: Int, value: Float)] = []

    public init(configuration: PitchDetectionConfiguration = .default) {
        self.configuration = configuration
    }

    /// Analyses the *most recent* samples. `gate` is the RMS threshold to apply; pass
    /// `nil` to use `configuration.minimumRMS`.
    public mutating func analyze(
        samples: [Float],
        sampleRate: Double,
        gate: Double? = nil,
        minimumClarity: Double? = nil,
        retaining trackedFrequency: Double? = nil,
        retentionGate: Double? = nil
    ) -> PitchAnalysis {
        let config = configuration
        let effectiveGate = max(gate ?? config.minimumRMS, 0)
        let requiredClarity = minimumClarity ?? config.minimumClarity

        guard sampleRate > 0, samples.count >= config.minimumSampleCount else {
            return .silent
        }

        let windowSize = min(samples.count, max(config.analysisWindowSize, config.minimumSampleCount))
        let windowStart = samples.count - windowSize
        prepareWindow(samples: samples, start: windowStart, size: windowSize)

        let rms = rootMeanSquare()
        let level = SignalMetrics.normalizedLevel(rms: rms)
        var analysis = PitchAnalysis(rms: rms, level: level, gate: effectiveGate)

        let isBelowAcquisitionGate = rms < effectiveGate
        let sustainGate = retentionGate ?? effectiveGate
        guard !isBelowAcquisitionGate || (trackedFrequency != nil && rms >= sustainGate) else {
            analysis.isGated = true
            return analysis
        }

        guard let estimate = estimatePeriod(sampleRate: sampleRate, minimumClarity: requiredClarity) else {
            analysis.isGated = isBelowAcquisitionGate
            return analysis
        }
        // Retention relaxes the clarity threshold *only for the same note*.
        // A loud but poorly periodic window must still earn a new acquisition.
        if let trackedFrequency, estimate.clarity < config.minimumClarity,
           abs(NoteMath.cents(from: estimate.frequency, to: trackedFrequency)) > 90 {
            analysis.isGated = isBelowAcquisitionGate
            return analysis
        }
        if isBelowAcquisitionGate {
            // A quieter window can continue the current note, but cannot acquire or
            // switch to another one through the lower sustain gate.
            guard let trackedFrequency, abs(NoteMath.cents(from: estimate.frequency, to: trackedFrequency)) <= 90 else {
                analysis.isGated = true
                return analysis
            }
            analysis.gate = sustainGate
        }

        if let trackedFrequency, trackedFrequency > estimate.frequency {
            let priorLag = (sampleRate / trackedFrequency).rounded()
            if priorLag >= 1, priorLag < Double(nsdf.count) {
                analysis.trackedPeriodSupported = nsdf[Int(priorLag)] >= Float(config.minimumClarity)
            }
        }
        analysis.frequency = estimate.frequency
        analysis.clarity = estimate.clarity
        analysis.lag = estimate.lag
        return analysis
    }

    /// Read an independently measured shorter period from this frame. This
    /// does not change the raw detector's chosen lag or its acquisition gate.
    func upperPeriod(near lag: Double, sampleRate: Double) -> (hz: Double, clarity: Double)? {
        let minLag = max(2, Int(sampleRate / configuration.maxFrequency))
        let maxLag = nsdf.count - 1
        let centre = Int(lag.rounded())
        let radius = max(2, centre / 40)
        let start = max(centre - radius, minLag + 1)
        let end = min(centre + radius, maxLag - 1)
        guard start <= end else { return nil }
        var i = start
        for j in start...end where nsdf[j] > nsdf[i] { i = j }
        guard nsdf[i] >= Float(max(0.6, configuration.minimumClarity)),
              nsdf[i] > nsdf[i - 1], nsdf[i] > nsdf[i + 1] else { return nil }
        let period = parabolicLag(around: i, minLag: minLag, maxLag: maxLag)
        let hz = sampleRate / period
        guard hz >= configuration.minFrequency, hz <= configuration.maxFrequency,
              !PitchOctaveContinuity.hasOddOvertones(window, period: lag * 2) else { return nil }
        return (hz, Double(nsdf[i]))
    }

    // MARK: - Window preparation

    private mutating func prepareWindow(samples: [Float], start: Int, size: Int) {
        if window.count != size {
            window = [Float](repeating: 0, count: size)
        }
        samples.withUnsafeBufferPointer { source in
            window.withUnsafeMutableBufferPointer { destination in
                guard let sourceBase = source.baseAddress, let destinationBase = destination.baseAddress else { return }
                destinationBase.update(from: sourceBase + start, count: size)
            }
        }

        // Remove DC offset: a floating input can carry a constant bias that would
        // otherwise dominate the very first autocorrelation lags.
        var sum: Float = 0
        for value in window { sum += value }
        let mean = sum / Float(size)
        if mean != 0 {
            for index in window.indices { window[index] -= mean }
        }
    }

    private func rootMeanSquare() -> Double {
        guard !window.isEmpty else { return 0 }
        let sumOfSquares = VectorMath.dot(window, 0, 0, count: window.count)
        return Double((sumOfSquares / Float(window.count)).squareRoot())
    }

    // MARK: - NSDF

    private mutating func estimatePeriod(
        sampleRate: Double,
        minimumClarity: Double
    ) -> (frequency: Double, clarity: Double, lag: Double)? {
        let config = configuration
        let count = window.count

        let minLag = max(2, Int((sampleRate / config.maxFrequency).rounded(.down)))
        let maxLag = min(Int((sampleRate / config.minFrequency).rounded(.up)), count / 2 - 1)
        guard maxLag > minLag + 2 else { return nil }

        // Every lag correlates the same number of samples so the NSDF stays comparable.
        let correlationLength = count - maxLag
        guard correlationLength >= 64 else { return nil }

        buildCumulativeEnergy()

        if nsdf.count != maxLag + 1 {
            nsdf = [Float](repeating: 0, count: maxLag + 1)
        }

        window.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            nsdf.withUnsafeMutableBufferPointer { output in
                guard let outputBase = output.baseAddress else { return }
                for lag in 0...maxLag {
                    let correlation = VectorMath.dot(base, base + lag, count: correlationLength)
                    let energy = cumulativeEnergy[correlationLength] + (cumulativeEnergy[lag + correlationLength] - cumulativeEnergy[lag])
                    outputBase[lag] = energy > 1e-12 ? (2 * correlation) / energy : 0
                }
            }
        }

        // NSDF is conceptually 1 at lag 0; enforce it even for a silent-ish window.
        nsdf[0] = 1

        guard let peak = selectPeak(minLag: minLag, maxLag: maxLag) else { return nil }
        guard peak.value >= Float(minimumClarity) else { return nil }

        let refinedLag = parabolicLag(around: peak.index, minLag: minLag, maxLag: maxLag)
        guard refinedLag > 0 else { return nil }

        let frequency = sampleRate / refinedLag
        guard frequency >= config.minFrequency, frequency <= config.maxFrequency else { return nil }

        if let lag = PitchFineRefinement.correctedLag(window, lag: refinedLag, clarity: Double(peak.value)),
           sampleRate / lag >= config.minFrequency, sampleRate / lag <= config.maxFrequency {
            return (sampleRate / lag, Double(peak.value), lag)
        }
        return (frequency, Double(peak.value), refinedLag)
    }

    private mutating func buildCumulativeEnergy() {
        let count = window.count
        if cumulativeEnergy.count != count + 1 {
            cumulativeEnergy = [Float](repeating: 0, count: count + 1)
        }
        var running: Float = 0
        cumulativeEnergy[0] = 0
        for index in 0..<count {
            running += window[index] * window[index]
            cumulativeEnergy[index + 1] = running
        }
    }

    /// McLeod peak picking.
    ///
    /// Take one maximum per positive region, normally bounded by negative
    /// NSDF values on both sides. Requiring these boundaries matters: a small
    /// non-harmonic component (pick noise, a stray high tone) puts a ripple on the nsdf
    /// whose little bumps would otherwise be mistaken for the period.
    ///
    /// The tallest peak is not the answer either: it is usually 2x or 3x the true period.
    /// MPM therefore reports the first peak, in increasing lag, that reaches
    /// `peakSelectionRatio` of the tallest one as the first candidate.
    private mutating func selectPeak(minLag: Int, maxLag: Int) -> (index: Int, value: Float)? {
        peaks.removeAll(keepingCapacity: true)

        // Replacing an otherwise usable shorter period risks halving a real
        // upper note. Require a nearly exact repeat (≤0.5% normalised mismatch)
        // before a newly admitted peak can overrule one.
        let strongRepeat: Float = 0.995
        var lag = 1
        while lag < maxLag {
            while lag < maxLag, nsdf[lag] < 0 { lag += 1 }
            let regionStart = lag
            while lag < maxLag, nsdf[lag] >= 0 { lag += 1 }
            let regionEnd = lag - 1

            // The lag-zero region is not a period estimate.
            guard regionStart > 0, nsdf[regionStart - 1] < 0, regionEnd >= regionStart else {
                continue
            }

            let lowerBound = max(regionStart, minLag)
            let upperBound = min(regionEnd, maxLag)
            guard lowerBound <= upperBound else { continue }

            var bestIndex = lowerBound
            for index in lowerBound...upperBound where nsdf[index] > nsdf[bestIndex] {
                bestIndex = index
            }
            guard nsdf[bestIndex] > 0 else { continue }
            if lag == maxLag {
                // Near the low-frequency limit the period can fit but the following
                // quarter cycle cannot. Require a strong local maximum with measured
                // samples on both sides; never treat a rising edge as a period.
                let hasAlternative = peaks.contains { $0.value >= Float(configuration.minimumClarity) }
                guard nsdf[bestIndex] >= (hasAlternative ? strongRepeat : 0.90),
                      nsdf[bestIndex] > nsdf[bestIndex - 1],
                      nsdf[bestIndex] > nsdf[bestIndex + 1] else { continue }
            }
            peaks.append((bestIndex, nsdf[bestIndex]))
        }

        guard let tallest = peaks.max(by: { $0.value < $1.value }) else { return nil }

        let required = tallest.value * Float(configuration.peakSelectionRatio)
        let first = peaks.first { $0.value >= required } ?? tallest

        // If odd partials are weak, alternate cycles look similar, but not
        // identical. Only choose a measured double-period peak when it explains
        // the waveform very well and the gain is larger than small fluctuations.
        // A true octave change has no such gain and needs no history to pass.
        let minimumGain: Float = 0.03
        let twice = 2 * first.index
        let tolerance = max(2, twice / 50)
        if twice <= maxLag + tolerance, tallest.value - first.value >= minimumGain,
           let longer = peaks.first(where: {
               abs($0.index - twice) <= tolerance && $0.value >= 0.90
           }), longer.value - first.value >= minimumGain {
            // Integer-lag quantisation can depress a narrow first peak. Compare
            // against its interpolated height, without changing the returned lag.
            let i = first.index
            let slope = nsdf[i + 1] - nsdf[i - 1]
            let curvature = 2 * nsdf[i] - nsdf[i - 1] - nsdf[i + 1]
            if curvature > 0, longer.value - first.value >= minimumGain + slope * slope / (8 * curvature) {
                // Near-perfect repeats retain their fast path. On acoustic
                // input a weaker repeat also needs independent spectral support.
                if longer.value >= strongRepeat || OddPartialEvidence.supports(
                    window, lag: parabolicLag(around: longer.index, minLag: minLag, maxLag: maxLag)
                ) {
                    return longer
                }
            }
        }
        return rankSubperiods(of: first, minLag: minLag, maxLag: maxLag)
    }

    /// When an unrelated low string rings, the strongest NSDF peak can be a
    /// common repeat of both notes. Retain measured candidates for the first
    /// few divisors of that peak. Do not invent lags or interfere with a
    /// near-perfect repeat or the separate sustained odd-partial check.
    private func rankSubperiods(
        of primary: (index: Int, value: Float), minLag: Int, maxLag: Int
    ) -> (index: Int, value: Float) {
        let floor = Float(max(configuration.minimumClarity, 0.5))
        guard primary.value >= floor, primary.value < 0.995,
              primary.index >= 2 * minLag, peaks.count > 1 else { return primary }

        let period = parabolicLag(around: primary.index, minLag: minLag, maxLag: maxLag)
        var best = primary
        var bestScore: Double?
        for peak in peaks {
            if peak.index >= primary.index { break }
            guard peak.index > minLag, peak.value >= floor else { continue }
            let lag = parabolicLag(around: peak.index, minLag: minLag, maxLag: maxLag)
            let ratio = period / lag
            let cycles = ratio.rounded()
            guard cycles >= 2, cycles <= 6, abs(ratio - cycles) <= 0.02 * cycles else { continue }

            let support = edgePeriodicity(lag: lag, maxLag: maxLag)
            guard support.total >= 0.7, support.weakerHalf >= 0.5 else { continue }
            // On close ties prefer the shorter repeat, but cap this advantage
            // so a very high partial cannot outweigh poor waveform agreement.
            let score = support.total + min(0.03, 0.02 * log2(cycles))
            let current = bestScore ?? edgePeriodicity(lag: period, maxLag: maxLag).total
            if score > current {
                best = peak
                bestScore = score
            } else {
                bestScore = current
            }
        }
        return best
    }

    /// Re-score measured periods on sample differences, which suppress the
    /// low-frequency energy dominating the original NSDF. Fractional delay
    /// matters because the difference signal emphasises upper partials.
    private func edgePeriodicity(lag: Double, maxLag: Int) -> (total: Double, weakerHalf: Double) {
        let shift = Int(lag)
        let mix = Float(lag - Double(shift))
        let count = window.count - maxLag - 1
        guard count >= 64, shift > 0, shift < maxLag else { return (0, 0) }
        var cross = 0.0, energy = 0.0, weakest = 1.0
        for half in 0..<2 {
            var xy: Float = 0, power: Float = 0
            for i in (half * count / 2)..<((half + 1) * count / 2) {
                let j = i + shift
                let x = window[i + 1] - window[i]
                let left = window[j + 1] - window[j]
                let right = window[j + 2] - window[j + 1]
                let y = left + mix * (right - left)
                xy += x * y
                power += x * x + y * y
            }
            guard power > 1e-12 else { return (0, 0) }
            weakest = min(weakest, Double(2 * xy / power))
            cross += Double(xy)
            energy += Double(power)
        }
        return (2 * cross / energy, weakest)
    }

    /// Sub-sample refinement of the NSDF peak with a parabola through three samples.
    private func parabolicLag(around index: Int, minLag: Int, maxLag: Int) -> Double {
        guard index > minLag, index < maxLag else { return Double(index) }
        let previous = Double(nsdf[index - 1])
        let current = Double(nsdf[index])
        let next = Double(nsdf[index + 1])
        let denominator = previous - 2 * current + next
        guard abs(denominator) > 1e-9 else { return Double(index) }
        let offset = 0.5 * (previous - next) / denominator
        guard abs(offset) <= 1 else { return Double(index) }
        return Double(index) + offset
    }
}
