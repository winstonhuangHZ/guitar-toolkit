import Foundation
@main struct Probe {
    static func main() {
        let gate = 0.003
        var failed = 0
        for hz in [196.0, 261.6256, 329.6276, 440.0] {
            for depth in [0.56, 0.65] {
                for order in [2, 3, 4] where hz / Double(order) > 55 {
                    for rate in [44_100.0, 48_000.0] {
                        for shift in 0..<6 {
                            let phase = 2 * Double.pi * Double(shift) / 6
                            let lower = hz / Double(order)
                            let start = CheckSignals.sine(frequency: hz, sampleRate: rate, count: 4096, amplitude: 0.0055, phase: phase)
                            let mod = CheckSignals.sine(frequency: lower, sampleRate: rate, count: 4096, amplitude: depth, phase: phase * 0.61)
                            let noise = CheckSignals.whiteNoise(count:4096, amplitude:0.0026, seed:UInt64(9009+shift))
                            let burst = CheckSignals.mix(zip(start,mod).map { x,m in x*(1+m) },noise)
                            let low = CheckSignals.sine(frequency: lower, sampleRate: rate, count: 4096, amplitude: 0.0055, phase: 0.75*phase)
                            let bass = CheckSignals.harmonicTone(fundamental: lower, amplitude: 0.012, harmonics: [1, 0.8, 0.4], sampleRate: rate, count: 4096, decay: 2)
                            let tones = [("mod",burst, hz),("pure", low,lower),("noise",CheckSignals.mix(low,noise),lower),("bass",CheckSignals.mix(bass,noise),lower),("other",CheckSignals.sine(frequency:hz*0.74,sampleRate:rate,count:4096,amplitude:0.0055),hz*0.74)]
                            var d = PitchDetector()
                            var s = PitchStabilizer()
                            for tick in 0..<5 {
                                let a = d.analyze(samples:start, sampleRate:rate, gate:gate, retaining:s.lastStableFrequency)
                                _ = s.process(a,at:Double(tick)*0.05)
                            }
                            for (kind,frame,expected) in tones {
                                var t = s
                                let a = d.analyze(samples:frame, sampleRate:rate, gate:gate, retaining:t.lastStableFrequency)
                                let r = t.process(a,at:0.25)
                                let follow = kind == "mod" ? start : frame
                                let next = d.analyze(samples:follow, sampleRate:rate, gate:gate, retaining:t.lastStableFrequency)
                                let q = t.process(next,at:0.30)
                                let ok = abs(note(r.frequency,expected)) < 50 && abs(note(q.frequency,expected)) < 50 && (kind == "mod" || !r.isHeld)
                                if !ok {failed+=1}
                                print(kind,hz,depth,order,rate,shift,a.frequency ?? -1,a.clarity,r.frequency ?? -1,r.isHeld,q.frequency ?? -1,ok)
                            }
                        }
                    }
                }
            }
        }
    }
    static func note(_ actual: Double?, _ expected: Double) -> Double {
        guard let actual else {return .infinity}
        return 1200 * log2(actual/expected)
    }
}
