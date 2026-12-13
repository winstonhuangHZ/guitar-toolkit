import Foundation
import GuitarTunerKit

private func pitched(_ frequency: Double, clarity: Double = 0.92, rms: Double = 0.05) -> PitchAnalysis {
    PitchAnalysis(
        rms: rms,
        level: SignalMetrics.normalizedLevel(rms: rms),
        gate: 0.003,
        frequency: frequency,
        clarity: clarity,
        lag: nil,
        isGated: false
    )
}

private func gatedAnalysis(rms: Double = 0.0005) -> PitchAnalysis {
    PitchAnalysis(rms: rms, level: 0, gate: 0.003, frequency: nil, clarity: 0, lag: nil, isGated: true)
}

private func unclear(rms: Double = 0.05) -> PitchAnalysis {
    PitchAnalysis(
        rms: rms,
        level: SignalMetrics.normalizedLevel(rms: rms),
        gate: 0.003,
        frequency: nil,
        clarity: 0.2,
        lag: nil,
        isGated: false
    )
}

func runPitchStabilizerChecks(_ runner: CheckRunner) {
    runner.group("Pitch stabilizer")
    checkAmbiguousSwitches(runner)

    // A single wild frame must not move the needle.
    var stabilizer = PitchStabilizer()
    var smoothed: Double?
    for frequency in [110.0, 110.0, 118.0, 110.0, 110.0] {
        smoothed = stabilizer.process(pitched(frequency), at: 0).frequency
    }
    runner.near(smoothed ?? .nan, 110, accuracy: 0.001, "median rejects a single outlier frame")

    for edge in [0, 4] {
        var heldMedian = PitchStabilizer()
        for index in 0..<5 {
            _ = heldMedian.process(pitched(index == edge ? 120 : 110), at: 0.05 * Double(index))
        }
        let frozen = heldMedian.process(gatedAnalysis(), at: 0.25)
        runner.near(frozen.frequency ?? 0, 110, accuracy: 0.001, "hold uses the median at either window edge")
        runner.isNil(frozen.rawFrequency, "held display cannot emit a fresh detection")
    }

    // A real drift has to come through.
    stabilizer = PitchStabilizer()
    for frequency in [108.0, 109.0, 110.0, 111.0, 112.0, 113.0] {
        smoothed = stabilizer.process(pitched(frequency), at: 0).frequency
    }
    runner.near(smoothed ?? .nan, 111, accuracy: 0.001, "slow drift is followed")

    // Switching strings clears the window instead of averaging across two notes.
    stabilizer = PitchStabilizer()
    _ = stabilizer.process(pitched(82.4069), at: 0)
    _ = stabilizer.process(pitched(82.4069), at: 0.05)
    let jumped = stabilizer.process(pitched(329.6276), at: 0.1)
    runner.near(jumped.frequency ?? .nan, 329.6276, accuracy: 0.5, "string change clears the history")

    // Holding a reading through a brief dropout.
    stabilizer = PitchStabilizer()
    _ = stabilizer.process(pitched(146.83), at: 0)
    let held = stabilizer.process(gatedAnalysis(), at: 0.2)
    runner.expect(held.isHeld, "gated frame holds the previous reading")
    runner.near(held.frequency ?? .nan, 146.83, accuracy: 0.001, "held value is the previous pitch")

    let expired = stabilizer.process(gatedAnalysis(), at: 0.5)
    runner.expect(expired.isHeld, "reading is still held at 0.5 s (hold is 1.5 s)")
    let wellExpired = stabilizer.process(gatedAnalysis(), at: 2.0)
    runner.expect(!wellExpired.isHeld, "hold expires eventually")
    runner.isNil(wellExpired.frequency, "reading clears after the hold expires")

    // Unclear frames (loud but not periodic) are trusted for less time.
    stabilizer = PitchStabilizer()
    _ = stabilizer.process(pitched(146.83), at: 0)
    runner.isNotNil(stabilizer.process(unclear(), at: 0.1).frequency, "unclear frame holds briefly")
    runner.isNil(stabilizer.process(unclear(), at: 1.0).frequency, "unclear frame expires sooner than a gated one")

    stabilizer = PitchStabilizer()
    _ = stabilizer.process(pitched(200), at: 0)
    stabilizer.reset()
    runner.isNil(stabilizer.process(gatedAnalysis(), at: 0.05).frequency, "reset clears the held value")
    runner.isNil(stabilizer.lastStableFrequency, "reset clears the last stable value")
}

/// A short gain fluctuation can introduce sidebands that briefly favour a
/// much longer period. The very same lower pitch can also be a real switch.
private func checkAmbiguousSwitches(_ runner: CheckRunner) {
    let rate = 48_000.0
    let carrier = 329.6276
    let tone = CheckSignals.sine(frequency: carrier, sampleRate: rate, count: 4096, amplitude: 0.0055)
    let noise = CheckSignals.whiteNoise(count: 4096, amplitude: 0.0026, seed: 9009)
    var detector = PitchDetector()
    var settled = PitchStabilizer()
    let initial = detector.analyze(samples: tone, sampleRate: rate, gate: 0.003)
    for i in 0..<5 { _ = settled.process(initial, at: 0.05 * Double(i)) }

    for divisor in [2.0, 3.0, 4.0] {
        let lower = carrier / divisor
        let modulation = CheckSignals.sine(frequency: lower, sampleRate: rate, count: 4096, amplitude: 0.65)
        let mixed = CheckSignals.mix(zip(tone, modulation).map { $0 * (1 + $1) }, noise)
        let suspect = detector.analyze(samples: mixed, sampleRate: rate, gate: 0.003, retaining: carrier)
        var probe = settled
        let held = probe.process(suspect, at: 0.25)
        runner.expect(held.isHeld && held.frequency == settled.lastStableFrequency, "hold ambiguous ÷\(divisor)")
        runner.near(held.rawFrequency ?? 0, lower, accuracy: 1, "raw observation survives a hold")
        var persistent = probe
        let confirmed = persistent.process(suspect, at: 0.30)
        runner.expect(!confirmed.isHeld && confirmed.frequency == suspect.frequency, "only defer one tick")
        let recovery = probe.process(initial, at: 0.30)
        runner.expect(!recovery.isHeld && recovery.frequency == initial.frequency, "recover on next frame")

        let newTone = CheckSignals.sine(frequency: lower, sampleRate: rate, count: 4096, amplitude: 0.0055)
        let change = detector.analyze(samples: CheckSignals.mix(newTone, noise), sampleRate: rate,
                                      gate: 0.003, retaining: carrier)
        var switched = settled
        let live = switched.process(change, at: 0.25)
        runner.expect(!live.isHeld, "new noisy string accepted immediately")
        runner.near(live.frequency ?? 0, lower, accuracy: 1, "new string wins over history")
    }
}
