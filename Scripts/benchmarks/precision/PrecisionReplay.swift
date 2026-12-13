// Headless tuner replay, before Apple input EQ. The production detector/tracker
// code comes from the supplied checkout. No production files are mutated.
import Foundation

@main
struct PrecisionReplay {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4, let rate = Double(args[2]), (8000...192000).contains(rate) else {
            fatalError("precision-replay FILE.f32 RATE PRESET")
        }
        let presets: [String: TuningPreset] = [
            "standard": .standardGuitar, "dadgad": .dadgad, "dropC": .dropC,
            "eight": .eightStringStandard, "chromatic": .chromatic
        ]
        guard let preset = presets[args[3]] else { fatalError("Unknown preset") }
        let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        precondition(!data.isEmpty && data.count % 4 == 0)
        var samples = [Float](repeating: 0, count: data.count / 4)
        _ = samples.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        precondition(samples.allSatisfy(\.isFinite))
        let selection = TuningSelection(preset: preset)
        let profile = AnalysisProfile.make(inputMode: .microphone, selection: selection)
        var config = PitchDetectionConfiguration.default
        config.minFrequency = profile.minFrequency
        config.maxFrequency = profile.maxFrequency
        #if SEPTEMBER
        config.analysisWindowSize = min(max(PitchDetectionConfiguration.default.analysisWindowSize,
                                            Int(4 * rate / max(config.minFrequency, 1))), 16384)
        var stabilizer = PitchStabilizer()
        var floor = NoiseFloorEstimator()
        #else
        config.analysisWindowSize = config.liveWindowSize(sampleRate: rate)
        var tracker = CalibratedPitchTracker()
        #endif
        var detector = PitchDetector(configuration: config)
        var evaluator = TunerEvaluator()
        let step = Int((rate * 0.05).rounded())
        // PitchDetector processes the suffix up to its configured window.
        let window = config.analysisWindowSize
        func show<T>(_ x: T?) -> String { x.map { String(describing: $0) } ?? "" }
        print("time,raw_hz,stable_hz,held,target_midi,target_hz,cents,gauge_cents,harmonic_divisor,rms,gate,clarity")
        for end in stride(from: step, through: samples.count, by: step) {
            let t = Double(end) / rate
            let frame = Array(samples[max(0, end-window)..<end])
            let stabilized: StabilizedPitch
            #if SEPTEMBER
            let analysis = detector.analyze(samples: frame, sampleRate: rate, gate: floor.gate,
                minimumClarity: stabilizer.isTracking ? config.retentionClarity : config.minimumClarity)
            floor.update(rms: analysis.rms, isSignalPresent: analysis.frequency != nil)
            stabilized = stabilizer.process(analysis, at: t)
            #else
            stabilized = tracker.process(frame, sampleRate: rate, time: t, detector: &detector)
            #endif
            let r = evaluator.evaluate(stabilized, selection: selection, timestamp: t)
            let gauge = r.isSignalPresent ? r.cents.map { String(format: "%+.1f", $0) } : nil
            var fields: [String] = [String(t), show(r.rawFrequency), show(r.frequency), r.isHeld ? "1" : "0",
                show(r.target?.note.midiNumber), show(r.target?.frequency), show(r.cents), show(gauge)]
            fields += [show(r.harmonicDivisor), String(r.rms), String(r.gate), String(r.clarity)]
            print(fields.joined(separator: ","))
        }
    }
}
