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


// Shadow comparison only. A short-hop candidate couples low-band level change
// with first-difference energy (a cheap high-frequency weighted spectral proxy).
// No change to the live microphone gate. Each hop is read exactly once.
func onsetTimes(_ signal: [Float], phaseSamples: Int) -> [Int] {
  let hop = rate / 100
  var previous: [(level: Double, edge: Double)] = []
  var onsets = [Int]()
  for start in stride(from: 1 + phaseSamples, to: signal.count - hop, by: hop) {
    var level = 0.0
    var edge = 0.0
    for i in start..<(start + hop) {
      let a = Double(signal[i])
      let delta = a - Double(signal[i-1])
      level += a * a
      edge += delta * delta
    }
    if previous.count == 5 {
      let prior = previous.map(\.level).sorted()[2]
      let priorEdge = previous.map(\.edge).sorted()[2]
      if level > prior * 1.25, edge > priorEdge * 3,
         start - (onsets.last ?? -rate) > rate * 16 / 100 {
        onsets.append(start)
      }
      previous.removeFirst()
    }
    previous.append((level, edge))
  }
  return onsets
}
let e7 = ToneSynthesizer.guitarStrum(ChordLibrary.voicing(id: "E7")!, duration: 1.8, sampleRate: Double(rate))
for delayMS in [300, 500, 800] {
  for gain in [0.0, 0.3, 0.5, 0.7, 1.0] {
    let delay = rate * delayMS / 1000
    var duplicates = 0
    var matched = [Int]()
    var nested = 0
    var adjacent = 0
    var total = 0
    let pairs = sources.map { ($0, $0) } + [(sources[0], e7), (e7, sources[0]), (sources[0], sources[1])]
    for (i, pair) in pairs.enumerated() {
      var mix = pair.0.map { 0.5 * $0 }
      for k in delay..<mix.count { mix[k] += Float(gain * 0.5) * pair.1[k-delay] }
      for phase in 0..<10 {
        let hits = onsetTimes(mix, phaseSamples: phase * rate / 1000).filter {
          $0 > rate * 16 / 100 && $0 < delay + rate * 4 / 10
        }
        let after = hits.filter { $0 >= delay - rate / 100 }
        let missed = after.isEmpty
        duplicates += hits.count - (gain > 0 && !missed ? 1 : 0)
        total += 1
        guard let onset = after.first else { continue }
        let lag = (onset + rate / 100 - delay) * 1000 / rate
        if i < 4 { matched.append(lag) }
        else if i < 6 { nested += 1 }
        else { adjacent += 1 }
      }
    }
    let median = matched.isEmpty ? "n/a" : String(matched.sorted()[matched.count/2])
    print("SHADOW delayMs=\(delayMS) gain=\(gain) same=\(matched.count)/40 nested=\(nested)/20 adjacent=\(adjacent)/10 extraEvents=\(duplicates)/\(total) medianSameDetectionMs=\(median)")
  }
}
