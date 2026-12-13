// Offline, deterministic mic-profile detector probe. Input: mono Float32 LE.
// Uses the real analysis types, bypassing AVAudioUnitEQ, device and UI.
import Foundation

let args = CommandLine.arguments
guard args.count == 4, ["pitch","standard","chord","spectrum"].contains(args[1]),
      let rate = Double(args[3]), (8000...192000).contains(rate) else {
    fatalError("replay pitch|standard|chord|spectrum FILE.f32 SAMPLE_RATE")
}
let mode = args[1]
let data = try Data(contentsOf: URL(fileURLWithPath: args[2]))
precondition(!data.isEmpty && data.count % 4 == 0)
var samples = [Float](repeating: 0, count: data.count / 4)
_ = samples.withUnsafeMutableBytes { data.copyBytes(to: $0) }
precondition(samples.allSatisfy(\.isFinite))
if mode == "spectrum" {
    let n = samples.count
    precondition(n >= 512 && n.nonzeroBitCount == 1)
    let magnitudes = SpectralTransform().transform(samples: samples, requestedSize: n)
    precondition(magnitudes.count == n / 2)
    magnitudes.forEach { print($0) }
    exit(0)
}
let selection = TuningSelection(preset: mode == "pitch" ? .chromatic : .standardGuitar)
let profile = AnalysisProfile.make(inputMode: .microphone, selection: selection)
var config = PitchDetectionConfiguration.default
config.minFrequency = profile.minFrequency
config.maxFrequency = profile.maxFrequency
config.analysisWindowSize = min(max(PitchDetectionConfiguration.default.analysisWindowSize, Int(4 * rate / max(config.minFrequency, 1))), 16384)
var detector = PitchDetector(configuration: config)
var stabilizer = PitchStabilizer()
var noiseFloor = NoiseFloorEstimator()
var evaluator = TunerEvaluator()
let chroma = ChromaAnalyzer()
chroma.referencePitch = selection.referencePitch
let chords = ChordDetector()
let step = Int((rate * 0.05).rounded())
let size = mode == "chord" ? chroma.maximumWindowSize : config.analysisWindowSize
func show<T>(_ x: T?) -> String { x.map { String(describing: $0) } ?? "" }
print(mode == "chord" ? "time,chord_root,chord_quality,chord_evidence,chord_confidence" :
      "time,raw_hz,stable_hz,held,target_midi,target_cents,rms,gate")
for end in stride(from: step, through: samples.count, by: step) {
    let time = Double(end) / rate
    if mode == "chord" && (end / step).isMultiple(of: 2) { continue }
    let frame = Array(samples[max(0, end-size)..<end])
    if mode == "chord" {
        let result = chords.detect(chroma.analyze(samples: frame, sampleRate: rate))
        print([String(time), show(result.best?.root.rawValue), show(result.best?.quality.rawValue),
               result.best == nil ? "legacyBlank" : (result.isConfident ? "legacyConfident" : "legacyUncertain"), String(result.confidence)].joined(separator: ","))
    } else {
        let analysis = detector.analyze(samples: frame, sampleRate: rate, gate: noiseFloor.gate,
            minimumClarity: stabilizer.isTracking ? config.retentionClarity : config.minimumClarity)
        noiseFloor.update(rms: analysis.rms, isSignalPresent: analysis.frequency != nil)
        let stable = stabilizer.process(analysis, at: time)
        let r = evaluator.evaluate(stable, selection: selection, timestamp: time)
        print([String(time), show(r.rawFrequency), show(r.frequency), r.isHeld ? "1" : "0",
               show(r.target?.note.midiNumber), show(r.cents), String(r.rms), String(r.gate)].joined(separator: ","))
    }
}
