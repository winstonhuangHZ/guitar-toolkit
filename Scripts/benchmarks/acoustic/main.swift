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
config.analysisWindowSize = config.liveWindowSize(sampleRate: rate)
var detector = PitchDetector(configuration: config)
var tracker = CalibratedPitchTracker()
var evaluator = TunerEvaluator()
let chroma = ChromaAnalyzer()
chroma.configure(for: selection.preset, capoFret: selection.capoFret, referencePitch: selection.referencePitch)
let chords = ChordDetector()
#if TEMPORAL_CHORDS
var card = ChordTemporalTracker(detector: chords)
#endif
let step = Int((rate * PitchDetectionConfiguration.liveUpdateInterval).rounded())
let size = mode == "chord" ? chroma.maximumWindowSize : config.analysisWindowSize
func show<T>(_ x: T?) -> String { x.map { String(describing: $0) } ?? "" }
print(mode == "chord" ? "time,chord_root,chord_quality,chord_evidence,chord_confidence,card_root,card_quality,card_evidence" :
      "time,raw_hz,stable_hz,held,target_midi,target_cents,rms,gate")
for end in stride(from: step, through: samples.count, by: step) {
    let time = Double(end) / rate
    if mode == "chord" && (end / step).isMultiple(of: 2) { continue }
    let frame = Array(samples[max(0, end-size)..<end])
    if mode == "chord" {
        let result = chords.detect(chroma.analyze(samples: frame, sampleRate: rate))
        #if TEMPORAL_CHORDS
        let live = card.update(result, at: time)
        #else
        let live = result
        #endif
        var fields: [String] = [String(time), show(result.best?.root.rawValue), show(result.best?.quality.rawValue),
               result.evidence.rawValue, String(result.confidence)]
        fields += [show(live.best?.root.rawValue), show(live.best?.quality.rawValue), live.evidence.rawValue]
        print(fields.joined(separator: ","))
    } else {
        let stable = tracker.process(frame, sampleRate: rate, time: time, detector: &detector)
        let r = evaluator.evaluate(stable, selection: selection, timestamp: time)
        print([String(time), show(r.rawFrequency), show(r.frequency), r.isHeld ? "1" : "0",
               show(r.target?.note.midiNumber), show(r.cents), String(r.rms), String(r.gate)].joined(separator: ","))
    }
}
