import Foundation
import GuitarTunerKit
import SwiftUI

struct FretboardHuntView: View {
    let controller: TunerController
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    private enum Mode: String, CaseIterable {
        case findAll = "Find All"
        case findOne = "Find a Note"
        case namePosition = "Name a Position"
    }

    @State private var mode = Mode.findAll
    @State private var promptedPosition: HuntRound.Position?
    @State private var positionGuess: Int?
    @State private var upperFret = 5
    @State private var lowerFret = 0
    @State private var pitchClasses: Set<Int> = [0, 2, 4, 5, 7, 9, 11]
    @State private var excludedStrings: Set<Int> = []
    @State private var octave: Int?
    @State private var showMarkers = true
    @State private var timed = false
    @State private var deadline: ContinuousClock.Instant?
    @State private var pausedTime: Duration?
    @State private var startedAt: ContinuousClock.Instant?
    @State private var activeDuration: Duration = .zero
    @State private var roundID = UUID()
    @State private var outcome: Outcome?
    @State private var frozenSeconds: Int64?
    @State private var nameMistakes = 0
    @AppStorage("recordsPracticeJournal") private var recordsPractice = true
    @State private var target: Int?
    @State private var round: HuntRound?
    @State private var bag: [Int] = []

    private enum Outcome { case correct, incorrect, expired }

    private var strings: [InstrumentString] {
        Array(controller.preset.strings(capoFret: controller.capoFret).reversed())
    }

    private var canAct: Bool { scenePhase == .active && outcome == nil && (deadline.map { ContinuousClock.now < $0 } ?? true) }
    private var visibleStrings: [Int] { strings.indices.filter { !excludedStrings.contains($0) } }
    private var positions: [Int: Set<HuntRound.Position>] {
        HuntRound.positions(openNotes: strings.map(\.midiNumber), frets: lowerFret...upperFret,
                            strings: Set(visibleStrings), pitchClasses: pitchClasses, octave: octave)
    }

    var body: some View {
        ToolkitPage(title: "Fretboard Hunt") {
            Text(ToolkitStrings.format("%@ · Capo %@ · Frets %@–%@", controller.preset.name, controller.capoFret.formatted(), lowerFret.formatted(), upperFret.formatted()))
                .foregroundStyle(.secondary)
            if let round, let target {
                let note = Note(midiNumber: 60 + target).name.sharpName
                ToolkitSection {
                    switch mode {
                    case .findAll, .findOne:
                        let prompt = ToolkitStrings.format(mode == .findAll ? "Find every %@" : "Find a %@", note)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note).toolkitDisplay()
                            Text(prompt).font(.callout).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(prompt)
                        .accessibilityAddTraits(.isHeader)
                    case .namePosition:
                        Text(ToolkitStrings.text("Name the marked position")).toolkitPageTitle()
                    }
                    ToolkitReadoutPair {
                        if mode != .namePosition {
                            ToolkitMetric(title: "Found", value: "\(round.independentlyFound.count) / \(mode == .findAll ? round.answers.count : 1)", role: .prominent)
                        }
                    } trailing: {
                        if let deadline {
                            TimelineView(.periodic(from: .now, by: 1)) { _ in
                                ToolkitMetric(title: "Time left", value: secondsLeft(until: deadline).formatted(), role: .choice)
                            }
                        } else if let frozenSeconds {
                            ToolkitMetric(title: "Time left", value: frozenSeconds.formatted(), role: .choice)
                        }
                    }
                    if mode != .namePosition {
                        ToolkitMetric(title: "Mistakes", value: round.mistakes.formatted())
                    }
                }
                HuntFretboard(
                    strings: strings,
                    visibleStrings: visibleStrings,
                    frets: lowerFret...upperFret,
                    leftHanded: leftHanded,
                    showMarkers: showMarkers,
                    note: note,
                    found: round.found,
                    wrong: round.lastMistake,
                    marked: promptedPosition,
                    interactive: mode != .namePosition && outcome == nil,
                    onSelect: select
                )
                if mode == .namePosition {
                    let notes = pitchClasses.sorted()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))]) {
                        ForEach(notes, id: \.self) { pitchClass in
                            Button(Note(midiNumber: 60 + pitchClass).name.sharpName) {
                                guard canAct else { return }
                                positionGuess = pitchClass
                                if pitchClass != target { nameMistakes += 1 }
                                finish(pitchClass == target ? .correct : .incorrect)
                            }
                            .buttonStyle(ToolkitButtonStyle())
                            .disabled(outcome != nil)
                        }
                    }
                } else if round.assisted {
                    Text(ToolkitStrings.text("Hint used")).foregroundStyle(.secondary)
                }
                if let outcome {
                    let message = switch outcome {
                    case .correct: round.assisted ? ToolkitStrings.text("Completed with help")
                        : ToolkitStrings.format("Correct · %@", note)
                    case .incorrect: mode == .namePosition
                        ? ToolkitStrings.format("Incorrect. Answer: %@.", note)
                        : ToolkitStrings.text("Incorrect")
                    case .expired: ToolkitStrings.text("Time’s up")
                    }
                    Text(message).font(.headline)
                }
                ToolkitActionRow {
                    if outcome != nil {
                        Button(ToolkitStrings.text("Next note")) { next() }
                            .buttonStyle(ToolkitButtonStyle(prominent: true))
                    } else if mode != .namePosition {
                        Button(ToolkitStrings.text("Hint")) {
                            guard canAct else { return }
                            self.round?.hint()
                            if self.round?.complete == true { finish(.correct) }
                        }.disabled(outcome != nil)
                    }
                    Button(ToolkitStrings.text("Skip")) {
                        guard canAct else { return }
                        rememberResult(skipped: true)
                        next()
                    }.disabled(outcome != nil)
                    Button(ToolkitStrings.text("Setup")) { reset() }
                }
            } else {
                Picker(ToolkitStrings.text("Mode"), selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text(ToolkitStrings.text($0.rawValue)).tag($0) }
                }
                Stepper(ToolkitStrings.format("First fret: %@", lowerFret.formatted()), value: $lowerFret, in: 0...upperFret)
                Stepper(ToolkitStrings.format("Last fret: %@", upperFret.formatted()), value: $upperFret, in: lowerFret...24)
                DisclosureGroup(ToolkitStrings.text("Custom filters")) {
                    ForEach(strings.indices, id: \.self) { string in
                        Toggle(ToolkitStrings.format("String %@ · %@", (string + 1).formatted(), strings[string].noteName), isOn: Binding(
                            get: { !excludedStrings.contains(string) },
                            set: { if $0 { excludedStrings.remove(string) } else { excludedStrings.insert(string) } }
                        ))
                    }
                    ForEach(0..<12) { pitch in
                        Toggle(Note(midiNumber: 60 + pitch).name.sharpName, isOn: Binding(
                            get: { pitchClasses.contains(pitch) },
                            set: { if $0 { pitchClasses.insert(pitch) } else { pitchClasses.remove(pitch) } }
                        ))
                    }
                    Picker(ToolkitStrings.text("Octave"), selection: $octave) {
                        Text(ToolkitStrings.text("Any octave")).tag(nil as Int?)
                        ForEach(0...8, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                    Toggle(ToolkitStrings.text("Show string names and fret numbers"), isOn: $showMarkers)
                    Toggle(ToolkitStrings.text("30-second rounds"), isOn: $timed)
                }
                Text(ToolkitStrings.format("Notes in range: %@", positions.count.formatted())).foregroundStyle(.secondary)
                Button(ToolkitStrings.text("Start")) { next() }.buttonStyle(ToolkitButtonStyle(prominent: true))
                    .disabled(positions.isEmpty)
                if positions.isEmpty { Text(ToolkitStrings.text("Choose filters with at least one playable position.")).foregroundStyle(.secondary) }
            }
        }
        .buttonStyle(ToolkitButtonStyle())
        .toggleStyle(ToolkitToggleStyle())
        .task(id: deadline) {
            guard let deadline else { return }
            let token = roundID
            do { try await ContinuousClock().sleep(until: deadline) } catch { return }
            guard !Task.isCancelled, roundID == token, self.deadline == deadline,
                  scenePhase == .active else { return }
            finish(.expired)
        }
        .onChange(of: scenePhase) { _, phase in
            guard round != nil, outcome == nil else { return }
            let now = ContinuousClock.now
            if phase == .active {
                if let pausedTime {
                    deadline = now.advanced(by: pausedTime)
                    self.pausedTime = nil
                }
                if startedAt == nil { startedAt = now }
            } else {
                if let deadline {
                    pausedTime = max(.zero, now.duration(to: deadline))
                    self.deadline = nil
                }
                if let startedAt {
                    activeDuration += startedAt.duration(to: now)
                    self.startedAt = nil
                }
            }
        }
        .onChange(of: controller.preset) { _, _ in reset() }
        .onChange(of: controller.capoFret) { _, _ in reset() }
    }

    private func reset() {
        roundID = UUID()
        startedAt = nil
        activeDuration = .zero
        pausedTime = nil
        deadline = nil
        frozenSeconds = nil
        outcome = nil
        target = nil
        round = nil
        bag = []
        promptedPosition = nil
        positionGuess = nil
    }

    private func select(_ position: HuntRound.Position) {
        guard canAct else { return }
        round?.select(position)
        if round?.complete == true { finish(.correct) }
        else if mode == .findOne, round?.lastMistake != nil { finish(.incorrect) }
    }

    private func secondsLeft(until deadline: ContinuousClock.Instant) -> Int64 {
        let remaining = ContinuousClock.now.duration(to: deadline).components
        return max(0, remaining.seconds + (remaining.attoseconds > 0 ? 1 : 0))
    }

    private func finish(_ outcome: Outcome) {
        guard self.outcome == nil else { return }
        self.outcome = outcome
        frozenSeconds = deadline.map { secondsLeft(until: $0) }
        deadline = nil
        rememberResult(skipped: outcome == .expired)
    }

    private func rememberResult(skipped: Bool = false) {
        guard recordsPractice, let round, let target else { return }
        let note = Note(midiNumber: 60 + target).name.sharpName
        let total = mode == .findAll ? round.answers.count : 1
        let found = mode == .namePosition ? (positionGuess == target ? 1 : 0) : round.independentlyFound.count
        let elapsed = (activeDuration + (startedAt?.duration(to: .now) ?? .zero)).components
        PracticeJournal.shared.record(GameHistoryEntry(
            id: roundID, game: .hunt, configuration: "\(mode.rawValue) · \(note)",
            correct: found, total: total, skipped: skipped ? 1 : 0,
            metrics: ["mistakes": round.mistakes + nameMistakes, "assisted": round.assisted ? 1 : 0,
                      "revealed": round.revealed.count],
            duration: Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
        ))
    }

    private func next() {
        let positions = positions
        if bag.isEmpty {
            bag = positions.keys.shuffled()
            if bag.count > 1, bag.last == target { bag.swapAt(0, bag.count - 1) }
        }
        guard let note = bag.popLast(), let answers = positions[note] else { return }
        roundID = UUID()
        activeDuration = .zero
        startedAt = .now
        pausedTime = nil
        outcome = nil
        frozenSeconds = nil
        nameMistakes = 0
        deadline = timed ? ContinuousClock().now.advanced(by: .seconds(30)) : nil
        target = note
        round = HuntRound(answers: answers, findAll: mode == .findAll)
        promptedPosition = mode == .namePosition ? answers.randomElement() : nil
        positionGuess = nil
    }
}
