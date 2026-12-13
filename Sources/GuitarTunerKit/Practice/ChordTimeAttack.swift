import Foundation

public struct ChordTimeAttack {
    public struct Attempt: Equatable {
        fileprivate let run: UUID
        public let number: Int
    }

    private let targets: [String]
    private let soundGroups: [String: String]
    private let shuffle: ([String]) -> [String]
    private var bag: [String] = []
    private var deadline: Double?
    public let id = UUID()

    public private(set) var remaining: Double
    public private(set) var target = ""
    public private(set) var choices: [String] = []
    public private(set) var score = 0
    public private(set) var streak = 0
    public private(set) var longestStreak = 0
    public private(set) var answered = 0
    public private(set) var skipped = 0
    public enum Feedback: Equatable {
        case correct, skipped(answer: String), incorrect(answer: String)
    }

    public private(set) var lastFeedback: Feedback?
    public var feedback: String {
        switch lastFeedback {
        case .correct: "Correct!"
        case .skipped(let answer): "Skipped. Answer: \(answer)."
        case .incorrect(let answer): "Incorrect. Answer: \(answer)."
        case nil: ""
        }
    }
    public private(set) var number = 0
    public var attempt: Attempt { Attempt(run: id, number: number) }
    public var running: Bool { deadline != nil }
    public var showingFeedback: Bool { lastFeedback != nil }
    public var finished: Bool { remaining <= 0 }

    /// Distinguish answer labels from sounds. For example, inversions of an
    /// augmented triad may have several legitimate root names; never offer two.
    public static func soundGroups(_ pool: [String: [ChordVoicing]]) -> [String: String] {
        pool.compactMapValues { shapes in
            shapes.first?.chordPitchClasses.sorted().map(String.init).joined(separator: ".")
        }
    }

    /// Versioned, order-independent comparison key. Old journal entries retain
    /// their original keys. The stable hash identifies the exact shape pool,
    /// including custom positions; it is not a cryptographic identity.
    public static func comparisonKey(pack: String, duration: Int, capo: Int, tuning: TuningPreset,
                                     position: Int, pool: [String: [ChordVoicing]]) -> String {
        let notes = tuning.strings.map { String($0.midiNumber) }
        let base = ([pack, String(duration), String(capo)] + notes).joined(separator: "/")
        let groups = soundGroups(pool)
        let count = min(4, Set(groups.values).count)
        var digest: UInt64 = 14_695_981_039_346_656_037
        for name in pool.keys.sorted() {
            let shapes = (pool[name] ?? []).map { shape in
                shape.frets.map { $0.map(String.init) ?? "x" }.joined(separator: ".")
            }.sorted().joined(separator: "|")
            for byte in (name + ":" + shapes + ";").utf8 {
                digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211
            }
        }
        return base + ";v2;pos=\(position);choices=\(count);pool=" + String(digest, radix: 16)
    }

    public init?(targets: [String], duration: Int, now: Double, soundGroups: [String: String] = [:],
                 shuffle: @escaping ([String]) -> [String] = { $0.shuffled() }) {
        let unique = Array(Set(targets)).sorted()
        guard Set(unique.map { soundGroups[$0] ?? $0 }).count >= 2, duration > 0 else { return nil }
        self.targets = unique
        self.soundGroups = soundGroups
        self.shuffle = shuffle
        remaining = Double(duration)
        deadline = now + remaining
        draw()
    }

    public mutating func tick(_ now: Double, run token: Attempt) {
        guard token == attempt, let deadline else { return }
        remaining = max(0, deadline - now)
        if finished { self.deadline = nil }
    }

    public mutating func pause(at now: Double) {
        tick(now, run: attempt)
        deadline = nil
    }

    public mutating func resume(at now: Double) {
        guard !finished, !running, !showingFeedback else { return }
        deadline = now + remaining
    }

    public mutating func submit(_ answer: String?, for token: Attempt, now: Double) {
        guard token == attempt, running else { return }
        tick(now, run: token)
        guard !finished, answer == nil || choices.contains(answer ?? "") else { return }
        if answer == target {
            score += 10
            streak += 1
            longestStreak = max(streak, longestStreak)
            lastFeedback = .correct
        } else {
            streak = 0
            lastFeedback = answer == nil ? .skipped(answer: target) : .incorrect(answer: target)
        }
        if answer == nil { skipped += 1 }
        answered += 1
        deadline = nil
    }

    public mutating func advanceAfterFeedback(for token: Attempt, now: Double) {
        guard token == attempt, showingFeedback else { return }
        lastFeedback = nil
        draw()
        resume(at: now)
    }

    private mutating func draw() {
        if bag.isEmpty {
            bag = shuffle(targets)
            if bag.last == target { bag.swapAt(0, bag.count - 1) }
        }
        target = bag.removeLast()
        var groups = Set([soundGroups[target] ?? target])
        let distractors = shuffle(targets.filter { $0 != target }).filter { candidate in
            groups.insert(soundGroups[candidate] ?? candidate).inserted
        }
        choices = shuffle([target] + Array(distractors.prefix(3)))
        number += 1
    }
}


/// Expensive voicing enumeration runs off the main actor and is shared across
/// windows. A tuning includes all open pitches, not just a possibly reused ID.
public actor PlayableChordCatalogue {
    public static let shared = PlayableChordCatalogue()
    public typealias Pool = [ChordChoice: [ChordVoicing]]
    private var cache: [TuningPreset: Pool] = [:]

    public func shapes(for tuning: TuningPreset) -> Pool {
        if let result = cache[tuning] { return result }
        guard !tuning.isChromatic else { return [:] }
        var result: Pool = [:]
        for root in NoteName.allCases {
            for quality in ChordQuality.allCases {
                if Task.isCancelled { return [:] }
                let shapes = ChordVoicingSearch.find(root: root, quality: quality, tuning: tuning, limit: 8)
                    .filter { $0.hasAllDefiningTones && $0.pitchClasses == $0.chordPitchClasses }
                if !shapes.isEmpty { result[ChordChoice(root: root, quality: quality)] = shapes }
            }
        }
        guard !Task.isCancelled else { return [:] }
        if cache.count >= 3, let oldest = cache.keys.first { cache[oldest] = nil }
        cache[tuning] = result
        return result
    }
}
