import Foundation

@testable import GuitarTunerKit

func noiseCheck() {
  var random: UInt64 = 7
  var noise: [Float] = []
  for _ in 0..<4096 {
    random = random &* 6_364_136_223_846_793_005 &+ 1
    noise.append(Float(Double(random >> 32) / 2147483648.0 - 1.0))
  }
  func sine(_ hz: Double) -> [Float] {
    (0..<4096).map { Float(0.025 * sin(2 * Double.pi * hz * Double($0) / 48000)) }
  }
  let g = sine(NoteMath.frequency(midiNumber: 55))
  let b = sine(NoteMath.frequency(midiNumber: 59))
  var setup = CalibratedPitchTracker()
  var seededDetector = PitchDetector()
  for index in 0..<6 {
    _ = setup.process(g, sampleRate: 48000, time: Double(index) * 0.05, detector: &seededDetector)
  }
  for scale in stride(from: 0.025, through: 0.09, by: 0.001) {
    let w = zip(b, noise).map { $0 + Float(scale) * $1 }
    var live = setup
    var fresh = CalibratedPitchTracker()
    var a = seededDetector
    var b = PitchDetector()
    let tracking = live.process(w, sampleRate: 48000, time: 0.30, detector: &a)
    let acquire = fresh.process(w, sampleRate: 48000, time: 0.30, detector: &b)
    if let raw = tracking.rawFrequency, let last = setup.stabilizer.lastStableFrequency,
      abs(NoteMath.cents(from: raw, to: last)) > 250, tracking.clarity < 0.4,
      acquire.rawFrequency == nil
    {
      print(
        "RETENTION prior=\(last) noiseScale=\(scale) clarity=\(tracking.clarity) newRaw=\(raw) displayed=\(tracking.frequency!) coldRaw=nil rms=\(tracking.analysis.rms) gate=\(tracking.analysis.gate)"
      )
      return
    }
  }
  print("RETENTION no counterexample found")
}

func shapes() {
  let hand = Set(ChordLibrary.guitar.map { ChordChoice(root: $0.root, quality: $0.quality) })
  var choices: [ChordChoice] = []
  var powerIssues: [ChordVoicing] = []
  var allShapes = 0
  for root in NoteName.allCases {
    for quality in ChordQuality.allCases {
      let s = ChordVoicingSearch.find(
        root: root, quality: quality, tuning: .standardGuitar, limit: 8)
      if s.contains(where: { $0.pitchClasses == $0.chordPitchClasses }) {
        choices.append(.init(root: root, quality: quality))
      }
      if quality == .power {
        let more = ChordVoicingSearch.find(root: root, quality: quality, tuning: .standardGuitar)
        powerIssues += more.filter { $0.pitchClasses.count < 2 }
        allShapes += more.count
      }
    }
  }
  let missing = choices.filter { !hand.contains($0) }
  #if REVIEW_DISTINCT_CREDIT
  print("CATALOG Standard E no favorites: handwritten=\(hand.count), enumerated=\(choices.count), additional=\(missing.count)")
  #else
  print(
    "CATALOG Standard E no favorites, pool roots×qualities with same cap=8 and exact class filter: handwritten=\(hand.count), offered=\(choices.count-missing.count), available=\(choices.count), excluded=\(missing.count); example \(missing.map(\.name).prefix(8))"
  )
  #endif
  print(
    "POWER standard root-only=\(powerIssues.count) of \(allShapes) examples \(powerIssues.prefix(3).map { $0.name + ":" + $0.frets.map { $0.map(String.init) ?? "x" }.joined(separator:"-") })"
  )
  for preset in [TuningPreset.dropD, .standardGuitar, .bassFourString, .sevenStringStandard] {
    #if REVIEW_DISTINCT_CREDIT
    let pc = ProgressionTemplate.popFour.resolve(in: .cMajor, tuning: preset).steps
    precondition(pc.count == 4 && pc.allSatisfy { $0.voicing.hasAllDefiningTones })
    #else
    let pc = ProgressionTemplate.popFour.resolve(in: .cMajor).steps
    #endif
    let incompatible = pc.filter {
      $0.voicing.tuning.strings.map(\.midiNumber) != preset.strings.map(\.midiNumber)
    }
    print(
      "TEMPLATE \((preset.name)) built-in shapes disregarding active tuning=\(incompatible.count) of \(pc.count)"
    )
  }
}

func hint() {
  let positions = HuntRound.positions(openNotes: [64, 59, 55, 50, 45, 40], frets: 0...5)[9]!
  var round = HuntRound(answers: positions, findAll: true)
  for _ in 0..<positions.count { round.hint() }
  #if REVIEW_DISTINCT_CREDIT
  print("HUNT independent=\(round.independentlyFound.count) hints=\(round.revealed.count) complete=\(round.complete) mastered=\(round.independentlyFound == positions)")
  #else
  print(
    "HUNT independent=0 hints=\(positions.count) complete=\(round.complete) found=\(round.found.count) assisted=\(round.assisted)"
  )
  #endif
}
noiseCheck()
shapes()
hint()
