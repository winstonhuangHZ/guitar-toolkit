import Foundation
import GuitarTunerKit

@MainActor
func runPracticeReviewChecks(_ runner: CheckRunner) {
    runner.group("Practice review and history")
    let date = Date(timeIntervalSince1970: 0)
    var review = PracticeReview()
    review.record(.incorrect, skill: "A", item: "shape 1", at: date)
    review.record(.assisted, skill: "A", item: "shape 2", at: date)
    review.record(.inconclusive, skill: "A", item: "noise", at: date)
    runner.equal(review.skills["A"]?.attempts, 2, "noise is not a skill attempt")
    runner.equal(review.skills["A"]?.lastItem, "shape 2", "variants retain their identity")
    runner.equal(review.skills["A"]?.unaidedCorrect, 0, "assisted is not independent mastery")
    runner.equal(review.order(["B", "C", "A", "D"], strategy: .smart, at: date), [2, 0, 1, 3],
                 "smart review mixes a due item with normal coverage")
    runner.equal(review.order(["A", "B"], strategy: .explore, at: date), [1, 0], "explore prefers new skills")
    runner.equal(PracticeReview.retryIndex(after: 2, count: 6), 6, "retry follows three intervening questions")
    runner.isNil(PracticeReview.retryIndex(after: 2, count: 5), "short sessions leave retries for later")
    review.record(.correct, skill: "A", item: "shape 2", at: date)
    review.record(.correct, skill: "A", item: "shape 3", at: date)
    runner.equal(review.skills["A"]?.nextReviewAt, date.addingTimeInterval(3 * 86_400), "independent success spaces review")
    let game = GameHistoryEntry(date: date, game: .pitch, configuration: "Fixed 20¢", correct: 4, total: 5,
                                skipped: 1, metrics: ["replays": 2])
    let encoded = try? JSONEncoder().encode(game)
    let decoded = encoded.flatMap { try? JSONDecoder().decode(GameHistoryEntry.self, from: $0) }
    runner.equal(decoded?.metrics["replays"], 2, "game metrics survive export")
    let questions = LearningQuestions.make(mode: .fretboard, difficulty: .advanced, count: 12,
                                            tuning: .standardGuitar, seed: 17)
    let ids = questions.map { $0.itemID(mode: .fretboard, tuning: .standardGuitar, capo: 0) }
    runner.expect(Set(ids).count > 1, "unrelated non-audio prompts never collapse into empty audio")
    if var changed = questions.first {
        changed.explanation = "说明文本已不同"
        changed.prompt = "译文"
        runner.equal(changed.itemID(mode: .fretboard, tuning: .standardGuitar, capo: 0), ids.first,
                     "editing the user interface preserves progress")
    }
    let filtered = HuntRound.positions(openNotes: [64, 59, 55, 50, 45, 40], frets: 2...5,
                                       strings: [0, 2, 5], pitchClasses: [9], octave: 3)
    runner.equal(filtered, [9: [.init(string: 2, fret: 2)]], "Hunt combines fret, physical string, pitch class and octave")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let path = folder.appendingPathComponent("journal.json")
    let suite = "journal-test-" + UUID().uuidString
    guard let store = UserDefaults(suiteName: suite) else { runner.expect(false, "scratch store"); return }
    defer {
        store.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }
    func open() -> PracticeJournal { PracticeJournal(fileURL: path, defaults: store, maximumEntries: 25) }
    let old = Data(#"{"version":1,"sessions":[]}"#.utf8)
    store.set(old, forKey: "practiceJournal.v1")
    let journal = open()
    journal.flush()
    runner.expect(journal.saveError == nil && FileManager.default.fileExists(atPath: path.path),
                  "migrate a v1 journal atomically")
    let v2 = Data(#"{"version":2,"sessions":[],"games":[]}"#.utf8)
    runner.expect(journal.restoreJSON(v2), "read v2 exports")
    for index in 0..<200 {
        journal.record(GameHistoryEntry(game: .timeAttack, configuration: "session-\(index)", correct: 1, total: 1))
    }
    journal.record(GameHistoryEntry(game: .hunt, configuration: "Hunt, \"A\"", correct: 0, total: 4,
                                     metrics: ["revealed": 4], duration: 2.5))
    journal.record(.correct, skill: "D", item: "1")
    journal.flush()
    let restored = open()
    runner.equal(restored.games.count, 25, "a burst coalesces into a bounded journal")
    runner.equal(restored.games.first?.duration, 2.5, "active duration survives a relaunch")
    runner.isNil(restored.games.last?.duration, "absent durations aren't invented")
    let csv = String(decoding: restored.exportCSV(), as: UTF8.self)
    runner.expect(csv.contains("\"Hunt, \"\"A\"\"\"") && csv.contains("\"\"revealed\"\":4") && csv.contains(",2.5,"),
                  "CSV quotes configuration and preserves metrics and duration")
    runner.expect(!restored.restoreJSON(Data("malformed".utf8)) && restored.games.count == 25,
                  "a malformed import does not clobber the working copy")
    if let export = restored.exportJSON() {
        runner.expect(restored.restoreJSON(export), "full JSON export round-trips")
    } else { runner.expect(false, "JSON export") }
    restored.resetReview()
    runner.expect(open().review.skills.isEmpty && open().games.count == 25, "review-only reset preserves history")
    try? Data("bad".utf8).write(to: path)
    let recovered = open()
    runner.expect(recovered.saveError != nil && recovered.games.count == 25, "restore the intact backup and report damage")
    recovered.record(game)
    recovered.flush()
    let quarantine = path.appendingPathExtension("unreadable")
    runner.equal(try? Data(contentsOf: quarantine), Data("bad".utf8),
                 "keep malformed data intact when recording new results")
    runner.expect(open().games.first?.id == game.id, "recovery permits new results")
    recovered.clear()
    runner.expect(!FileManager.default.fileExists(atPath: quarantine.path), "clear removes detached recovery copies")
    try? Data("bad".utf8).write(to: path)
    runner.expect(open().games.isEmpty && open().review.skills.isEmpty, "clear invalidates old recovery and legacy data")
    let invalid = PracticeJournal(fileURL: path.appendingPathComponent("inside-file"), defaults: store)
    invalid.record(game)
    invalid.flush()
    runner.isNotNil(invalid.saveError, "write failures must be observable")
}
