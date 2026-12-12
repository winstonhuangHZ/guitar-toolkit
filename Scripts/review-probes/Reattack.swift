import Foundation

@testable import GuitarTunerKit

// Synthetic gate-isolation experiment. This feeds calculated waveform RMS to the actual
// ChordAttackGate. No mic/EQ, chroma recognition, UI, or player timing is being simulated.
func rms(_ samples: [Float], _ end: Int) -> Double {
  let start = max(0, end - 4096)
  let count = Double(end - start)
  var sum = 0.0
  var sumSquared = 0.0
  for s in samples[start..<end] {
    let x = Double(s)
    sum += x
    sumSquared += x * x
  }
  return max(0, sumSquared / count - pow(sum / count, 2)).squareRoot()
}
let rate = 48_000
let names = ["E", "C", "D", "Am"]
let shapes = names.map { ChordLibrary.voicing(id: $0)! }
let sources = shapes.map {
  ToneSynthesizer.guitarStrum($0, duration: 1.8, sampleRate: Double(rate))
}
for delayMS in [300, 500, 800] {
  for relAmplitude in [0.0, 0.3, 0.5, 0.7, 1.0] {
    let delay = rate * delayMS / 1000
    var n = 0
    var allowed = 0
    var early = 0
    for (shape, tone) in zip(shapes, sources) {
      var samples = tone.map { 0.5 * $0 }
      for index in delay..<samples.count {
        samples[index] += Float(0.5 * relAmplitude) * tone[index - delay]
      }
      let target = shape.chordPitchClasses
      for phase in stride(from: 100, through: 190, by: 10) {
        n += 1
        var gate = ChordAttackGate()
        gate.consume(target, rms: rms(samples, phase * rate / 1000))
        for ms in stride(from: phase + 100, through: delayMS + 400, by: 100) {
          if gate.allowsAnswer(for: target, rms: rms(samples, ms * rate / 1000)) {
            if ms <= delayMS { early += 1 } else { allowed += 1 }
            break
          }
        }
      }
    }
    print(
      "REARM delayMs=\(delayMS) secondGain=\(relAmplitude) phases=\(n) rearmedAfter=\(allowed) early=\(early)"
    )
  }
}
