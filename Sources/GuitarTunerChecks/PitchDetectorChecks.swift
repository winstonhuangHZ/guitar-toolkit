import Foundation
import GuitarTunerKit

private let checkSampleRate = 48_000.0

private func analyze(
    _ samples: [Float],
    configuration: PitchDetectionConfiguration = .default,
    sampleRate: Double? = nil,
    gate: Double? = nil
) -> PitchAnalysis {
    var detector = PitchDetector(configuration: configuration)
    return detector.analyze(
        samples: samples,
        sampleRate: sampleRate ?? checkSampleRate,
        gate: gate
    )
}

private func cents(_ measured: Double?, from target: Double) -> Double {
    guard let measured else { return .infinity }
    return NoteMath.cents(from: measured, to: target)
}

func runPitchDetectorChecks(_ runner: CheckRunner) {
    runner.group("Pitch detector")

    // MARK: Tuning accuracy

    let lowE = 82.4069
    let lowEResult = analyze(CheckSignals.sine(frequency: lowE, sampleRate: checkSampleRate, count: 4096))
    runner.isNotNil(lowEResult.frequency, "low E is detected")
    runner.less(abs(cents(lowEResult.frequency, from: lowE)), 3, "low E accuracy in cents")
    runner.greater(lowEResult.clarity, 0.9, "low E clarity")

    for midi in [40, 45, 50, 55, 59, 64] {
        let target = NoteMath.frequency(of: Note(midiNumber: midi))
        let samples = CheckSignals.sine(frequency: target, sampleRate: checkSampleRate, count: 4096)
        let result = analyze(samples)
        runner.less(
            abs(cents(result.frequency, from: target)),
            5,
            "MIDI \(midi) (\(target) Hz) accuracy"
        )
    }

    let detuned = lowE * CheckSignals.ratio(forCents: 18)
    let detunedResult = analyze(CheckSignals.sine(frequency: detuned, sampleRate: checkSampleRate, count: 4096))
    runner.near(cents(detunedResult.frequency, from: detuned), 0, accuracy: 3, "18 cents out of tune")

    // MARK: Harmonic content

    // Upper partials of a stiff string run sharp. The reference is the
    // first partial, including its fractional detune, not the nearest note.
    var phases = CheckSignals.Random(seed: 294)
    for rate in [44_100.0, 48_000.0] {
        for hz in [82.73, 198.17, 328.46] {
            for stiffness in [0.0, 0.0004, 0.0009] {
                var signal = [Float](repeating: 0, count: 4096)
                for partial in 1...12 {
                    let k = Double(partial)
                    let stretch = sqrt((1 + stiffness * k * k) / (1 + stiffness))
                    let tone = CheckSignals.sine(
                        frequency: hz * k * stretch, sampleRate: rate, count: signal.count,
                        amplitude: partial == 1 ? 0.012 : 0.2 / k,
                        phase: phases.nextUnit() * 2 * Double.pi
                    )
                    signal = CheckSignals.mix(signal, tone)
                }
                let reading = analyze(signal, sampleRate: rate)
                runner.less(
                    abs(cents(reading.frequency, from: hz)), 1,
                    "weak first partial at \(hz) Hz, B=\(stiffness), \(rate) Hz sample rate"
                )
            }
        }
    }

    let fundamental = 196.0
    let rich = CheckSignals.harmonicTone(
        fundamental: fundamental,
        harmonics: [1.0, 0.6, 0.45, 0.3, 0.2, 0.15],
        sampleRate: checkSampleRate,
        count: 4096
    )
    runner.near(cents(analyze(rich).frequency, from: fundamental), 0, accuracy: 6, "harmonic-rich tone")

    // A neck pickup with the tone rolled off can hand the tuner a 2nd harmonic that is
    // louder than the fundamental; reporting the octave would be a real bug.
    let secondHarmonic = CheckSignals.harmonicTone(
        fundamental: lowE,
        harmonics: [1.0, 2.6, 1.8, 1.1, 0.7],
        sampleRate: checkSampleRate,
        count: 4096
    )
    let harmonicResult = analyze(secondHarmonic)
    runner.near(cents(harmonicResult.frequency, from: lowE), 0, accuracy: 15, "fundamental wins over 2.6x 2nd harmonic")
    runner.expect(
        abs(cents(harmonicResult.frequency, from: lowE * 2)) > 50,
        "no octave error: expected ~\(lowE) Hz, got \(String(describing: harmonicResult.frequency)) Hz"
    )

    // A bright pickup feeds the detector lots of upper harmonics.
    let bright = CheckSignals.harmonicTone(
        fundamental: lowE,
        harmonics: [1.0, 0.35, 0.25, 0.2, 0.95, 0.2, 0.15, 0.85, 0.15, 0.1],
        sampleRate: checkSampleRate,
        count: 4096
    )
    runner.near(cents(analyze(bright).frequency, from: lowE), 0, accuracy: 10, "bright tone with strong upper harmonics")

    // Out-of-band bleed (pick squeal, string noise). In the app the input filters keep
    // most of this out of the detector; what matters here is that it cannot produce an
    // octave error or a wildly wrong answer.
    var pickNoise = CheckSignals.sine(frequency: lowE, sampleRate: checkSampleRate, count: 4096, amplitude: 0.3)
    pickNoise = CheckSignals.mix(
        pickNoise,
        CheckSignals.sine(frequency: 3000, sampleRate: checkSampleRate, count: 4096, amplitude: 0.06)
    )
    let bleedResult = analyze(pickNoise)
    runner.less(
        abs(cents(bleedResult.frequency, from: lowE)),
        40,
        "3 kHz bleed does not drag the pitch far: got \(String(describing: bleedResult.frequency)) Hz"
    )

    let decaying = CheckSignals.harmonicTone(
        fundamental: 146.8324,
        amplitude: 0.5,
        harmonics: [1.0, 0.5, 0.3],
        sampleRate: checkSampleRate,
        count: 4096,
        decay: 4
    )
    runner.near(cents(analyze(decaying, gate: 0.002).frequency, from: 146.8324), 0, accuracy: 8, "decaying note")

    // Other hardware rates.
    let at44 = analyze(
        CheckSignals.sine(frequency: 110, sampleRate: 44_100, count: 4096),
        sampleRate: 44_100
    )
    runner.near(cents(at44.frequency, from: 110), 0, accuracy: 4, "44.1 kHz sample rate")

    // MARK: Gating

    let silence = analyze([Float](repeating: 0, count: 4096))
    runner.isNil(silence.frequency, "silence is gated")
    runner.expect(silence.isGated, "silence is flagged as gated")
    runner.near(silence.rms, 0, accuracy: 1e-12, "silence RMS")

    let quietNoise = analyze(
        CheckSignals.whiteNoise(count: 4096, amplitude: 0.004, seed: 42),
        gate: 0.02
    )
    runner.isNil(quietNoise.frequency, "quiet noise stays under the gate")
    runner.expect(quietNoise.isGated, "quiet noise is flagged as gated")

    let loudNoise = analyze(CheckSignals.whiteNoise(count: 4096, amplitude: 0.3, seed: 7))
    runner.isNil(loudNoise.frequency, "broadband noise never looks periodic")

    let tooShort = analyze(CheckSignals.sine(frequency: 110, sampleRate: checkSampleRate, count: 100))
    runner.isNil(tooShort.frequency, "very short input is ignored")
    runner.near(tooShort.rms, 0, accuracy: 1e-12, "very short input RMS")

    // MARK: Range limits

    var narrow = PitchDetectionConfiguration.default
    narrow.minFrequency = 200
    narrow.maxFrequency = 400
    let outsideRange = analyze(
        CheckSignals.sine(frequency: 110, sampleRate: checkSampleRate, count: 4096),
        configuration: narrow
    )
    runner.isNil(outsideRange.frequency, "110 Hz is rejected by a 200-400 Hz search range")

    var bass = PitchDetectionConfiguration.default
    bass.minFrequency = 30
    bass.analysisWindowSize = 8192
    let bassTarget = NoteMath.frequency(of: Note(midiNumber: 28)) // E1, 41.2 Hz
    let bassTone = CheckSignals.harmonicTone(
        fundamental: bassTarget,
        harmonics: [1.0, 0.7, 0.4, 0.25],
        sampleRate: checkSampleRate,
        count: 8192
    )
    runner.near(
        cents(analyze(bassTone, configuration: bass).frequency, from: bassTarget),
        0,
        accuracy: 12,
        "E1 on a 5-string bass range"
    )

    // A low A just above the detector floor has a full peak but no trailing
    // zero crossing. A rising edge alone (the 54 Hz control) must not qualify.
    for rate in [44_100.0, 48_000.0] {
        let edge = CheckSignals.harmonicTone(
            fundamental: 55.25, harmonics: [0.35, 1], sampleRate: rate, count: 4096
        )
        runner.near(cents(analyze(edge, sampleRate: rate).frequency, from: 55.25), 0, accuracy: 2,
                    "bracketed period at low search edge, \(rate) Hz")
        let below = CheckSignals.sine(frequency: 54, sampleRate: rate, count: 4096)
        runner.isNil(analyze(below, sampleRate: rate).frequency, "rising NSDF edge is not a peak")
    }

    // The second partial dominates, but alternate cycles differ. A genuine
    // octave leap on the next frame, with only even partials, must still pass.
    for hz in [46.2493, lowE, 146.8324, 415.3047] {
        var detector = PitchDetector(configuration: bass)
        var previous: Double?
        for multiple in [1.0, 2.0, 1.0] {
            let weights = multiple == 1 ? [0.16, 1, 0.08, 0.2] : [0, 1, 0, 0.2]
            let frame = CheckSignals.harmonicTone(
                fundamental: hz, harmonics: weights, sampleRate: checkSampleRate,
                count: 8192, decay: 1
            )
            let reading = detector.analyze(samples: frame, sampleRate: checkSampleRate, retaining: previous)
            runner.near(cents(reading.frequency, from: hz * multiple), 0, accuracy: 2,
                        "weak odd partials vs genuine octave, \(hz) × \(multiple)")
            previous = reading.frequency
        }
    }

    // No target snapping: a detuned high E follows the actual signal regardless
    // of the player's choice of concert pitch.
    for reference in [432.0, 440.0, 442.0] {
        let highE = reference * pow(2, -5.0 / 12) * CheckSignals.ratio(forCents: -7.25)
        let signal = CheckSignals.harmonicTone(
            fundamental: highE, harmonics: [0.18, 1, 0.06, 0.18],
            sampleRate: checkSampleRate, count: 4096
        )
        runner.near(cents(analyze(signal).frequency, from: highE), 0, accuracy: 0.5,
                    "detuned high E with A = \(reference)")
    }

    // Bleed from a different note can make the second peak marginally
    // stronger without supporting a coherent lower fundamental.
    let withBleed = CheckSignals.mix(
        CheckSignals.sine(frequency: 220, sampleRate: checkSampleRate, count: 4096),
        CheckSignals.sine(frequency: 125, sampleRate: checkSampleRate, count: 4096, amplitude: 0.06)
    )
    runner.near(cents(analyze(withBleed).frequency, from: 220), 0, accuracy: 5,
                "nearby bass bleed must not halve an upper note")

    // MARK: Level reporting

    let quiet = analyze(CheckSignals.sine(frequency: 220, sampleRate: checkSampleRate, count: 4096, amplitude: 0.01))
    let loud = analyze(CheckSignals.sine(frequency: 220, sampleRate: checkSampleRate, count: 4096, amplitude: 0.5))
    runner.less(quiet.level, loud.level, "level follows amplitude")
    runner.greater(loud.level, 0.8, "a loud signal nearly fills the meter")
}
