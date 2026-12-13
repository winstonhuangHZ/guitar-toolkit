import Foundation
import GuitarTunerKit
import SwiftUI

struct ChordTimeAttackView: View {
    let controller: TunerController
    var quickPlay = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AppStorage("timeAttack.pack") private var pack = Pack.open
    @AppStorage("timeAttack.duration") private var duration = 30
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true
    @State private var catalog: [Pack: [String: [ChordVoicing]]] = [:]
    @State private var loadedInput: Input?
    @State private var didQuickPlay = false
    @State private var game: ChordTimeAttack?
    @State private var sessionPool: [String: [ChordVoicing]] = [:]
    @State private var bestKey = ""
    @State private var sessionDuration = 0
    @State private var diagram: ChordVoicing?
    @State private var showsLearning = false
    @State private var showsCustom = false
    @AppStorage("timeAttack.customChords") private var customChords = ""
    @AppStorage("timeAttack.customPosition") private var customPosition = 0
    #if os(macOS)
    @FocusState private var gameFocused: Bool
    #endif

    private enum Pack: String, CaseIterable, Sendable {
        case open = "Open chords"
        case barre = "Barre chords"
        case extended = "Sevenths & suspended"
        case all = "All playable chords"
        case favorites = "My favourites"
        case custom = "Custom selection"
    }

    private struct Input: Equatable, Sendable {
        let tuning: TuningPreset
        let capo: Int
        let favorites: [ChordChoice]
    }

    private var input: Input {
        Input(tuning: controller.preset, capo: controller.capoFret,
              favorites: QuickSelections.shared.favoriteChords)
    }

    private var pool: [String: [ChordVoicing]] { pool(for: pack) }

    private func pool(for pack: Pack) -> [String: [ChordVoicing]] {
        guard pack == .custom else { return catalog[pack] ?? [:] }
        let selected = Set(customChords.split(separator: "|").map(String.init))
        let all = catalog[.all] ?? [:]
        return all.reduce(into: [:]) { result, item in
            guard selected.contains(item.key) else { return }
            let shapes = item.value.filter { shape in
                switch customPosition {
                case 1: shape.baseFret <= 4
                case 2: shape.baseFret > 4
                default: true
                }
            }
            if !shapes.isEmpty { result[item.key] = shapes }
        }
    }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var hasChoices: Bool { Set(ChordTimeAttack.soundGroups(pool).values).count >= 2 }

    var body: some View {
        ToolkitPage(title: "Chord Time Attack") {
            if let game { play(game) } else { setup }
        }
        .task(id: input) {
            let request = input
            game = nil
            loadedInput = nil
            let task = Task.detached(priority: .userInitiated) { await Self.makeCatalog(request) }
            let result = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled else { return }
            catalog = result
            loadedInput = request
            if quickPlay, !didQuickPlay {
                didQuickPlay = true
                if hasChoices { start() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active, game?.running == true else { return }
            game?.pause(at: now)
            if game?.finished == true { saveBest() }
        }
        .onDisappear { game = nil }
        .sheet(isPresented: $showsCustom) { customSetup.toggleStyle(ToolkitToggleStyle()) }
        .sheet(isPresented: $showsLearning) {
            VStack {
                HStack {
                    Spacer()
                    Button(ToolkitStrings.text("Done")) { showsLearning = false }.padding()
                }
                LearningView(controller: controller, modes: LearningMode.games)
            }
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ToolkitStrings.text("Recognise as many chords as you can."))
            Button(ToolkitStrings.text("Untimed learning")) { showsLearning = true }
            Text(input.tuning.name + " · " + (input.capo == 0 ? ToolkitStrings.text("No capo") : ToolkitStrings.format("Capo %@", input.capo.formatted())))
                .foregroundStyle(.secondary)
            if loadedInput != input {
                ProgressView(ToolkitStrings.text("Finding playable chords…"))
            } else {
                Text(ToolkitStrings.text("What to practise")).tunerSectionTitle()
                ForEach(Pack.allCases, id: \.self) { option in
                    let names = pool(for: option).keys.sorted()
                    Button {
                        pack = option
                        if option == .custom { showsCustom = true }
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(ToolkitStrings.text(option.rawValue)).font(.headline)
                                Text(names.isEmpty ? ToolkitStrings.text("No playable chords") :
                                     ToolkitStrings.playableChordCount(names.count) + " · " + names.prefix(8).joined(separator: ", "))
                                    .font(.caption)
                            }
                            Spacer()
                            if pack == option { Image(systemName: "checkmark") }
                        }
                        .frame(minHeight: 44)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(ToolkitButtonStyle(prominent: pack == option))
                    .accessibilityAddTraits(pack == option ? .isSelected : [])
                }
                ToolkitChoiceGroup(title: "Challenge duration", selection: $duration, values: [30, 60, 120]) { Text(Duration.seconds($0).formatted(.units(allowed: [.seconds], width: .abbreviated))) }
                if !hasChoices {
                    Text(ToolkitStrings.text("Choose a pack with at least two playable chords for this tuning."))
                        .foregroundStyle(.secondary)
                }
                Button(ToolkitStrings.text("Start")) { start() }
                    .buttonStyle(ToolkitButtonStyle(prominent: true))
                    .disabled(!hasChoices)
            }
        }
    }

    private var customSetup: some View {
        ToolkitPage(title: "Custom selection") {
            Picker(ToolkitStrings.text("Position"), selection: $customPosition) {
                Text(ToolkitStrings.text("Any")).tag(0)
                Text(ToolkitStrings.text("Positions 1–4")).tag(1)
                Text(ToolkitStrings.text("Higher positions")).tag(2)
            }
            let selected = Set(customChords.split(separator: "|").map(String.init))
            ForEach((catalog[.all] ?? [:]).keys.sorted(), id: \.self) { name in
                Toggle(name, isOn: Binding(
                    get: { selected.contains(name) },
                    set: { enabled in
                        var updated = selected
                        if enabled { updated.insert(name) } else { updated.remove(name) }
                        customChords = updated.sorted().joined(separator: "|")
                    }
                ))
            }
            Button(ToolkitStrings.text("Done")) { showsCustom = false }.buttonStyle(ToolkitButtonStyle(prominent: true))
        }
    }

    private func play(_ session: ChordTimeAttack) -> some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                ToolkitReadoutPair {
                    ToolkitMetric(title: "Score", value: session.score.formatted(), role: .hero)
                } trailing: {
                    if !session.finished {
                        ToolkitMetric(title: "Time left", value: Duration.seconds(session.remaining.rounded(.up))
                            .formatted(.time(pattern: .minuteSecond)), role: .prominent)
                    }
                }
                Divider()
                ToolkitReadoutPair {
                    ToolkitMetric(title: "Streak", value: session.streak.formatted())
                } trailing: {
                    ToolkitMetric(title: "Question", value: session.number.formatted())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tunerCard()
            if session.finished {
                let best = PracticeJournal.shared.games.filter { $0.game == .timeAttack && $0.configuration == bestKey }
                    .compactMap { $0.metrics["score"] }.max() ?? session.score
                Text(ToolkitStrings.text("Time’s up")).toolkitPageTitle()
                Text(ToolkitStrings.format("%@ correct of %@ · Longest streak %@", (session.score / 10).formatted(), session.answered.formatted(), session.longestStreak.formatted()))
                Text(ToolkitStrings.format("Personal best: %@", best.formatted()))
                Button(ToolkitStrings.text("Play again")) { start() }.buttonStyle(ToolkitButtonStyle(prominent: true))
            } else {
                if session.running || session.showingFeedback {
                    if let diagram {
                        ChordDiagramView(voicing: diagram, showsFretNumbers: input.capo > 0, revealsName: false)
                            .frame(maxHeight: 250)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .tunerInset()
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: dynamicType.isAccessibilitySize ? 1 : 2)) {
                        ForEach(session.choices.indices, id: \.self) { index in
                            answerButton(index, session: session)
                        }
                    }
                    .disabled(!session.running)
                    VStack(spacing: 3) {
                        if session.showingFeedback {
                            Text(session.target).toolkitDisplay(.prominent)
                                .accessibilityHidden(true)
                        }
                        Text(localizedFeedback(session.lastFeedback))
                            .font(.callout.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 60)
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.updatesFrequently)
                    ToolkitActionRow {
                        Button(ToolkitStrings.text("Pause")) { game?.pause(at: now) }
                        Button(ToolkitStrings.text("Skip")) { submit(nil, for: session.attempt) }
                    }
                    .disabled(!session.running)
                } else {
                    Text(ToolkitStrings.text("Paused"))
                    Button(ToolkitStrings.text("Resume")) { game?.resume(at: now) }
                }
            }
            Button(ToolkitStrings.text(session.finished ? "Back to setup" : "Quit")) { game = nil }
        }
        .buttonStyle(ToolkitButtonStyle())
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .focused($gameFocused)
        .onAppear { gameFocused = true }
        .onKeyPress(keys: ["1", "2", "3", "4"], phases: .down) { press in
            guard session.running, let digit = Int(press.characters),
                  session.choices.indices.contains(digit - 1) else { return .ignored }
            submit(session.choices[digit - 1], for: session.attempt)
            return .handled
        }
        #endif
        .task(id: session.running ? session.attempt : nil) {
            guard session.running else { return }
            let token = session.attempt
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard !Task.isCancelled else { return }
                game?.tick(now, run: token)
                if game?.finished == true {
                    saveBest()
                    return
                }
            }
        }
        .task(id: session.showingFeedback && scenePhase == .active ? session.attempt : nil) {
            guard session.showingFeedback, scenePhase == .active else { return }
            let token = session.attempt
            let delay = session.lastFeedback == .correct ? 200 : 500
            do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
            guard !Task.isCancelled, game?.attempt == token, game?.showingFeedback == true,
                  scenePhase == .active else { return }
            game?.advanceAfterFeedback(for: token, now: now)
            updateDiagram()
        }
    }

    private func answerButton(_ index: Int, session: ChordTimeAttack) -> some View {
        let answer = session.choices[index]
        return Button {
            submit(answer, for: session.attempt)
        } label: {
            HStack {
                #if os(macOS)
                Text("\(index + 1)").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                #endif
                Text(answer)
                    .toolkitDisplay(.choice)
                    .multilineTextAlignment(.center)
                if session.showingFeedback, answer == session.target {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.vertical, 4)
        }
        .buttonStyle(ToolkitButtonStyle(prominent: session.showingFeedback && answer == session.target))
        .accessibilityValue(session.showingFeedback && answer == session.target ? ToolkitStrings.text("Correct!") : "")
    }

    private func localizedFeedback(_ feedback: ChordTimeAttack.Feedback?) -> String {
        switch feedback {
        case .correct: ToolkitStrings.text("Correct!")
        case .skipped(let answer): ToolkitStrings.format("Skipped. Answer: %@.", answer)
        case .incorrect(let answer): ToolkitStrings.format("Incorrect. Answer: %@.", answer)
        case nil: ToolkitStrings.text("Choose the chord shown.")
        }
    }

    private func start() {
        guard loadedInput == input, scenePhase == .active else { return }
        sessionPool = pool
        sessionDuration = duration
        bestKey = ChordTimeAttack.comparisonKey(pack: pack.rawValue, duration: duration, capo: input.capo,
            tuning: input.tuning, position: pack == .custom ? customPosition : 0, pool: sessionPool)
        game = ChordTimeAttack(targets: Array(sessionPool.keys), duration: duration, now: now,
                               soundGroups: ChordTimeAttack.soundGroups(sessionPool))
        updateDiagram()
    }

    private func submit(_ answer: String?, for attempt: ChordTimeAttack.Attempt) {
        guard scenePhase == .active else { return }
        game?.submit(answer, for: attempt, now: now)
        if game?.finished == true { saveBest() }
    }

    private func updateDiagram() {
        diagram = game.flatMap { sessionPool[$0.target]?.randomElement() }
    }

    private func saveBest() {
        guard recordsPractice, let game else { return }
        PracticeJournal.shared.record(GameHistoryEntry(
            id: game.id, game: .timeAttack, configuration: bestKey,
            correct: game.score / 10, total: game.answered, skipped: game.skipped,
            metrics: ["score": game.score, "longestStreak": game.longestStreak],
            duration: Double(sessionDuration) - game.remaining
        ))
    }

    private nonisolated static func makeCatalog(_ input: Input) async -> [Pack: [String: [ChordVoicing]]] {
        let openNames = ["C", "G", "D", "A", "E", "Am", "Em", "Dm"]
        let extended: Set<ChordQuality> = [.dominantSeventh, .majorSeventh, .minorSeventh, .sus2, .sus4]
        let favorites = Set(input.favorites)
        let choices = await PlayableChordCatalogue.shared.shapes(for: input.tuning)
        var result: [Pack: [String: [ChordVoicing]]] = [:]
        for (choice, shapes) in choices {
            if Task.isCancelled { return [:] }
            let sounding = ChordChoice(root: InstrumentCalculations.transpose(choice.root, by: input.capo),
                                       quality: choice.quality)
            result[.all, default: [:]][sounding.name] = shapes
            if extended.contains(choice.quality) { result[.extended, default: [:]][sounding.name] = shapes }
            if favorites.contains(sounding) { result[.favorites, default: [:]][sounding.name] = shapes }
            let open = shapes.filter { $0.frets.contains(0) && $0.baseFret == 1 }
            if openNames.contains(choice.name), !open.isEmpty { result[.open, default: [:]][sounding.name] = open }
            let barre = shapes.filter { !(ChordFingeringSolver.solve($0.frets)?.barres.isEmpty ?? true) }
            if !barre.isEmpty { result[.barre, default: [:]][sounding.name] = barre }
        }
        return result
    }
}
