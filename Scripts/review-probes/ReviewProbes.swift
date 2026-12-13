// Standalone, synthetic and offline. Compile with -enable-testing against the unmodified kit.
import Foundation

@testable import GuitarTunerKit

final class Capture: @unchecked Sendable {
  private let lock = NSLock()
  private var seen: [TunerReading] = []
  let done = DispatchSemaphore(value: 0)
  func receive(_ r: TunerReading) {
    lock.lock()
    defer { lock.unlock() }
    seen.append(r)
    if seen.count == 6 { done.signal() }
  }
  var reads: [TunerReading] { lock.withLock { seen } }
}
func pluck(_ hz: Double, level: Double = 0.1, count: Int = 4096) -> [Float] {
  (0..<count).map { Float(level * sin(2 * Double.pi * hz * Double($0) / 48000)) }
}
func chroma(_ labels: [Int: Double]) -> ChromaProfile {
  ChromaProfile(weights: (0..<12).map { labels[$0] ?? 0 }, isSilent: false)
}
func runStall() {
  let ring = AudioSampleRingBuffer(sampleRate: 48_000)
  let engine = AnalysisPipeline(ringBuffer: ring, selection: .default)
  let log = Capture()
  engine.setWorkload(spectrum: false, chroma: false)
  engine.onReading = { log.receive($0) }
  let e2 = pluck(NoteMath.frequency(midiNumber: 40))
  let t0 = Date.timeIntervalSinceReferenceDate
  precondition(e2.withUnsafeBufferPointer { ring.append($0) })
  engine.start()
  let reached = log.done.wait(timeout: .now() + 1.5)
  engine.stop()
  let readings = Array(log.reads.prefix(6))
  var check = ChordShapeCheck(
    voicing: ChordLibrary.voicing(id: "E")!, referencePitch: 440, startedAt: (readings.first?.timestamp ?? t0) - 0.001, initialRMS: 0)
  var bend = BendTrainer()
  for reading in readings {
    check.ingest(reading, playback: false)
    _ = bend.ingest(reading, playback: false)
  }
  print(
    "STALL writes=1 samples=\(ring.availableSampleCount) sixInTime=\(reached == .success) readings=\(readings.count) fresh=\(readings.filter { !$0.isHeld && $0.rawFrequency != nil }.count) distinctTimestamps=\(Set(readings.map(\.timestamp)).count) shapeAdvances=\(check.completed) bendState=\(bend.state)"
  )
}
func runHold() {
  var s = PitchStabilizer()
  for i in 0..<4 { _ = s.process(.init(frequency: 110, clarity: 0.95), at: Double(i) * 0.05) }
  let before = s.process(.init(frequency: 120, clarity: 0.8), at: 0.2)
  let after = s.process(.init(isGated: true), at: 0.25)
  print(
    "HOLD before=\(before.frequency!) after=\(after.frequency!) held=\(after.isHeld) deltaCents=\(NoteMath.cents(from: after.frequency!, to: before.frequency!))"
  )
}
func runStartup() {
  let tuning = TuningSelection(preset: .bassFiveString, referencePitch: 442)
  let pipeline = AnalysisPipeline(ringBuffer: AudioSampleRingBuffer(), selection: tuning)
  guard let analyzer = Mirror(reflecting: pipeline).descendant("chromaAnalyzer") as? ChromaAnalyzer
  else {
    print("STARTUP introspection not available")
    return
  }
  let target = ChromaAnalyzer()
  target.configure(
    for: tuning.preset, capoFret: tuning.capoFret, referencePitch: tuning.referencePitch)
  print(
    "STARTUP requested=442Hz/\(target.firstMIDINote)/\(target.maximumWindowSize) actual=\(analyzer.referencePitch)Hz/\(analyzer.firstMIDINote)/\(analyzer.maximumWindowSize)"
  )
  let mic = AnalysisProfile.make(inputMode: .microphone, selection: .default)
  let pickup = AnalysisProfile.make(inputMode: .pickup, selection: .default)
  print("LOWPASS mic=\(mic.lowPassFrequency!)Hz pickup=\(pickup.lowPassFrequency!)Hz")
}
func runScoring() {
  let c = ChordLibrary.voicing(id: "C")!
  let cm7 = ChordLibrary.voicing(id: "Cmaj7")!
  let clean = chroma([0: 1, 4: 1, 7: 1])
  let extra = chroma([0: 1, 4: 1, 7: 1, 6: 1])
  for (voicing, signal) in [(c, extra), (cm7, clean)] {
    let step = ProgressionStep(id: 0, voicing: voicing, beats: 1)
    var t = ProgressionTrainer(
      progression: .init(
        id: "one", templateID: "one", name: "one", detail: "", key: .cMajor, steps: [step]))
    let ev = ChordEvaluator().evaluate(chroma: signal, target: voicing)
    let outcome = t.onBeat(chroma: signal)!.scored!
    print(
      "SCORE target=\(voicing.name) missing=\(ev.missingNoteNames) extras=\(ev.unexpectedNoteNames) evaluator=\(ev.isCorrect) progression=\(outcome.outcome) score=\(outcome.bestScore)"
    )
  }
  let cstep = ProgressionStep(id: 0, voicing: c, beats: 1)
  var t = ProgressionTrainer(
    progression: .init(
      id: "two", templateID: "two", name: "two", detail: "", key: .cMajor, steps: [cstep, cstep]))
  _ = t.onBeat(chroma: clean)
  _ = t.onBeat(chroma: .silent)
  print("ACCURACY outcomes=\(t.scores.map(\.outcome)) accuracy=\(t.accuracy)")
  let question = LearningQuestions.make(
    mode: .play, difficulty: .beginner, count: 1, tuning: .standardGuitar,
    chordRange: [.init(root: .c, quality: .major)], seed: 7)[0]
  let detector = ChordDetector()
  outer: for third in [1.0, 0.8, 0.6, 0.45, 0.38, 0.32, 0.3, 0.29, 0.26, 0.2] {
    for fifth in [0.0, 0.1, 0.2, 0.25, 0.3, 0.4, 0.5, 1] {
      let signal = chroma([0: 1, 4: third, 7: fifth])
      let det = detector.detect(signal)
      let ev = ChordEvaluator().evaluate(chroma: signal, target: c)
      if det.evidence == .tentative && !ev.isCorrect && question.matchesDetectedChord(det, capo: 0)
      {
        print(
          "TENTATIVE weights C:1 E:\(third) G:\(fifth) best=\(det.name!) confidence=\(det.confidence) evaluator=\(ev.isCorrect) matchingShortcut=true"
        )
        break outer
      }
    }
  }
  let target: Set<Int> = [4, 8, 11]
  for levels in [[0.040, 0.030, 0.050, 0.045], [0.032, 0.015, 0.035, 0.042]] {
    var gate = ChordAttackGate()
    gate.consume(target, rms: 0.054)
    print(
      "GATE seed=0.054 input=\(levels) allows=\(levels.map { gate.allowsAnswer(for:target,rms:$0) })"
    )
  }
}
#if REVIEW_DISTINCT_CREDIT
// Exercise the pipeline, not just the judgement helpers. All endpoints here
// are synthetic host seconds; no microphone or speaker loopback is involved.
func checkOutputBoundary() {
  var mask = ClickExclusion()
  mask.schedule(at: 4.5, duration: 0.02)
  var samples = [Float](repeating: 1, count: 48000)
  mask.suppress(in: &samples, rate: 48000, endingAt: 5)
  precondition(samples[24000] == 0 && samples[24010] == 0)
  precondition(samples[12000] == 1 && samples[38000] == 1)
  mask.reset()
  var afterReset = [Float](repeating: 1, count: 48000)
  mask.suppress(in: &afterReset, rate: 48000, endingAt: 5)
  precondition(afterReset.allSatisfy { $0 == 1 })

  let ring = AudioSampleRingBuffer(sampleRate: 48000)
  let engine = AnalysisPipeline(ringBuffer: ring, selection: .default)
  let signal = pluck(110)
  let log = Capture()
  let arrived = DispatchSemaphore(value: 0)
  engine.setWorkload(spectrum: false, chroma: false)
  engine.onReading = { reading in log.receive(reading); arrived.signal() }
  engine.excludeInput(through: 10)
  // The end is clear, but the first half of the window still contains output.
  precondition(signal.withUnsafeBufferPointer { ring.append($0, endTime: 10.04) })
  engine.start()
  precondition(arrived.wait(timeout: .now() + 0.25) == .timedOut)
  precondition(signal.withUnsafeBufferPointer { ring.append($0, endTime: 10.15) })
  precondition(arrived.wait(timeout: .now() + 3) == .success)
  engine.stop()
  precondition(log.reads.count == 1 && log.reads.first?.timestamp == 10.15)
  print("OUTPUT synthetic overlapping=0 clean=1 narrowClick=true")
}
checkOutputBoundary()
#endif
runStall()
runHold()
runStartup()
runScoring()
