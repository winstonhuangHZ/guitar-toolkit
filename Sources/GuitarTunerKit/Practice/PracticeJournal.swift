import Foundation
import Observation

public struct LearningResult: Codable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let mode: LearningMode
    public let difficulty: LearningDifficulty
    public let seconds: Double
    public let correct: Int
    public let total: Int
    public let skipped: Int
    public let uncertain: Int?
    public let noSignal: Int?
    public let confirmationTimes: [Double]?
    public let tuning: TuningPreset?
    public let capo: Int?
    public let review: [LearningQuestion]

    public init(mode: LearningMode, difficulty: LearningDifficulty, seconds: Double,
                correct: Int, total: Int, skipped: Int, review: [LearningQuestion], uncertain: Int = 0, noSignal: Int = 0, confirmationTimes: [Double] = [], tuning: TuningPreset? = nil, capo: Int? = nil) {
        id = UUID()
        date = Date()
        self.mode = mode
        self.difficulty = difficulty
        self.seconds = seconds
        self.correct = correct
        self.total = total
        self.skipped = skipped
        self.tuning = tuning
        self.capo = capo
        self.review = review
        self.uncertain = uncertain
        self.noSignal = noSignal
        self.confirmationTimes = confirmationTimes
    }
}

struct PracticeJournalDocument: Codable, Sendable {
    let version: Int
    let sessions: [LearningResult]
    let games: [GameHistoryEntry]?
    let review: PracticeReview?

    init(sessions: [LearningResult], games: [GameHistoryEntry], review: PracticeReview) {
        version = 3
        self.sessions = sessions
        self.games = games
        self.review = review
    }

    static func read(_ data: Data) -> Self? {
        guard let document = try? JSONDecoder().decode(Self.self, from: data),
              (1...3).contains(document.version) else { return nil }
        return document
    }
}

/// Immutable snapshots enter a single utility queue in user-action order. Only
/// the most recent pending snapshot is encoded, never on the render actor.
private final class JournalWriter: @unchecked Sendable {
    struct Snapshot: Sendable {
        let revision: UInt64
        let document: PracticeJournalDocument
        let resetRecovery: Bool
    }

    let url: URL
    var recovery: URL { url.appendingPathExtension("previous") }
    var unreadable: URL { url.appendingPathExtension("unreadable") }
    private let queue = DispatchQueue(label: "com.guitartuner.practice-writer", qos: .utility)
    private var work: DispatchWorkItem?
    private var pending: Snapshot?
    private var lastFailure: String?

    init(url: URL) { self.url = url }

    func submit(_ snapshot: Snapshot, report: @escaping @Sendable (UInt64, String?) -> Void) {
        queue.async { [self] in
            work?.cancel()
            pending = snapshot
            let task = DispatchWorkItem { [weak self] in
                guard let self, let next = self.pending, next.revision == snapshot.revision else { return }
                self.persist(next)
                report(next.revision, self.lastFailure)
            }
            work = task
            queue.asyncAfter(deadline: .now() + .milliseconds(250), execute: task)
        }
    }

    func flush() -> String? {
        queue.sync {
            work?.cancel()
            if let pending { persist(pending) }
            return lastFailure
        }
    }

    private func persist(_ snapshot: Snapshot) {
        work = nil
        do {
            let data = try JSONEncoder().encode(snapshot.document)
            let files = FileManager.default
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // A new practice result must not silently destroy an unreadable or
            // newer-format journal. Keep a bounded, never-auto-imported rescue copy.
            if snapshot.resetRecovery {
                try data.write(to: recovery, options: .atomic)
                if files.fileExists(atPath: unreadable.path) { try files.removeItem(at: unreadable) }
            } else if files.fileExists(atPath: url.path) {
                let old = try Data(contentsOf: url)
                if PracticeJournalDocument.read(old) != nil {
                    try old.write(to: recovery, options: .atomic)
                } else {
                    if !files.fileExists(atPath: unreadable.path) {
                        try old.write(to: unreadable, options: .atomic)
                    }
                    if (try? Data(contentsOf: recovery)).flatMap(PracticeJournalDocument.read) == nil {
                        try data.write(to: recovery, options: .atomic)
                    }
                }
            } else if !files.fileExists(atPath: recovery.path) {
                try data.write(to: recovery, options: .atomic)
            }
            try data.write(to: url, options: .atomic)
            pending = nil
            lastFailure = nil
        } catch {
            lastFailure = error.localizedDescription
        }
    }
}

@MainActor
@Observable
public final class PracticeJournal {
    public static let shared = PracticeJournal(fileURL: defaultURL, defaults: .standard)
    private static var defaultURL: URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return directory.appendingPathComponent("GuitarToolkit/practice-v3.json")
    }
    public private(set) var sessions: [LearningResult] = []
    public private(set) var games: [GameHistoryEntry] = []
    public private(set) var review = PracticeReview()
    public private(set) var saveError: String?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let writer: JournalWriter
    @ObservationIgnored private let maximumEntries: Int
    @ObservationIgnored private var revision: UInt64 = 0

    public init(fileURL: URL, defaults: UserDefaults, maximumEntries: Int = 1000) {
        self.defaults = defaults
        self.writer = JournalWriter(url: fileURL)
        self.maximumEntries = max(1, maximumEntries)
        let files = FileManager.default
        let exists = files.fileExists(atPath: fileURL.path)
        let hasRecovery = files.fileExists(atPath: writer.recovery.path)
        let source: Data?
        if exists || hasRecovery {
            if let data = try? Data(contentsOf: fileURL), PracticeJournalDocument.read(data) != nil {
                source = data
            } else {
                source = try? Data(contentsOf: writer.recovery)
                saveError = "The latest journal was damaged. A previous snapshot was restored."
            }
        } else {
            source = defaults.data(forKey: "practiceJournal.v2") ?? defaults.data(forKey: "practiceJournal.v1")
        }
        if let source, let document = PracticeJournalDocument.read(source) {
            apply(document)
            if !exists && !hasRecovery { save() }
        } else if source != nil || exists || hasRecovery {
            saveError = "Unable to read the journal. The damaged data has not been discarded."
        }
    }

    private func apply(_ document: PracticeJournalDocument) {
        sessions = Array(document.sessions.prefix(maximumEntries))
        games = Array((document.games ?? []).prefix(maximumEntries))
        review = document.review ?? PracticeReview()
    }

    public func record(_ result: LearningResult) {
        guard sessions.first?.id != result.id else { return }
        sessions.insert(result, at: 0)
        if sessions.count > maximumEntries { sessions.removeLast() }
        save()
    }

    public func record(_ result: GameHistoryEntry) {
        guard !games.contains(where: { $0.id == result.id }) else { return }
        games.insert(result, at: 0)
        if games.count > maximumEntries { games.removeLast() }
        save()
    }

    public func record(_ outcome: PracticeReview.Outcome, skill: String, item: String,
                       at date: Date = .now, legacySkill: String? = nil) {
        guard outcome != .inconclusive else { return }
        if let legacySkill { review.migrate(legacy: legacySkill, to: skill) }
        review.record(outcome, skill: skill, item: item, at: date)
        save()
    }

    public func resetReview() {
        review = PracticeReview()
        save(resetRecovery: true)
        flush()
        removeLegacyIfSaved()
    }

    public func clear() {
        sessions.removeAll()
        games.removeAll()
        review = PracticeReview()
        save(resetRecovery: true)
        flush()
        removeLegacyIfSaved()
    }

    private func removeLegacyIfSaved() {
        guard saveError == nil else { return }
        for key in ["practiceJournal.v1", "practiceJournal.v2", "timeAttack.bestScores",
                    "fretboardHunt.lastResult", "pitchChallenge.lastResult"] {
            defaults.removeObject(forKey: key)
        }
    }

    private var document: PracticeJournalDocument {
        PracticeJournalDocument(sessions: sessions, games: games, review: review)
    }

    public func exportJSON() -> Data? { try? JSONEncoder().encode(document) }

    /// Validate the entire export before replacing anything. Unsupported versions
    /// and malformed JSON cannot erase the current journal.
    @discardableResult
    public func restoreJSON(_ data: Data) -> Bool {
        guard let restored = PracticeJournalDocument.read(data) else { return false }
        apply(restored)
        save(resetRecovery: true)
        flush()
        return saveError == nil
    }

    public func exportCSV() -> Data {
        let date = ISO8601DateFormatter()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        func csv(_ fields: [String]) -> String {
            fields.map { value in
                if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
                    return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                }
                return value
            }.joined(separator: ",")
        }
        var rows = ["id,date,mode,difficulty,active_seconds,correct,total,skipped,uncertain_questions,no_signal_questions,confirmation_seconds,configuration,metrics_json"]
        for session in sessions {
            let times = (session.confirmationTimes ?? []).map { String($0) }.joined(separator: " ")
            let setup = [session.tuning?.id, session.capo.map { "capo=\($0)" }].compactMap { $0 }.joined(separator: "/")
            rows.append(csv([session.id.uuidString, date.string(from: session.date), session.mode.rawValue,
                session.difficulty.rawValue, String(session.seconds), String(session.correct), String(session.total),
                String(session.skipped), session.uncertain.map(String.init) ?? "", session.noSignal.map(String.init) ?? "",
                times, setup, ""]))
        }
        for game in games {
            let metrics = (try? encoder.encode(game.metrics)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            rows.append(csv([game.id.uuidString, date.string(from: game.date), game.game.rawValue, "",
                game.duration.map { String($0) } ?? "", String(game.correct), String(game.total), String(game.skipped),
                "", "", "", game.configuration, metrics]))
        }
        return Data(rows.joined(separator: "\r\n").utf8)
    }

    /// Explicitly drain writes only on lifecycle boundaries and destructive changes.
    public func flush() {
        guard revision > 0 else { return }
        saveError = writer.flush()
    }

    private func save(resetRecovery: Bool = false) {
        revision &+= 1
        writer.submit(.init(revision: revision, document: document, resetRecovery: resetRecovery)) {
            [weak self] number, failure in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == number else { return }
                self.saveError = failure
            }
        }
    }
}
