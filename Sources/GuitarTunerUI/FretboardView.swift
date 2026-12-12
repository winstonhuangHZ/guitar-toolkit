import GuitarTunerKit
import SwiftUI

/// A scrollable sounding-pitch map, with fret numbers relative to the capo.
struct FretboardView: View {
    @Bindable var controller: TunerController
    @State private var root: NoteName = .a
    @State private var scale: GuitarScale = .minorPentatonic
    @State private var showDegrees = false
    @State private var selected: String?
    @State private var upperFrets = false
    private let rootColor = TunerTheme.accent
    private let toneColor = TunerTheme.surface
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    private let boardColor = TunerTheme.surface
    private var displayedFrets: [Int] { leftHanded ? Array(frets.reversed()) : Array(frets) }
    private let lineColor = Color.primary
    private var frets: ClosedRange<Int> { upperFrets ? 13...24 : 0...12 }

    // Consecutive equal-tempered fret spaces shrink by the twelfth root of two.
    // Each range is scaled independently so both octaves remain readable.
    private func fretWidth(_ fret: Int) -> CGFloat {
        guard fret > 0 else { return 44 }
        // Preserve the proportional spacing on touch screens. Even the narrowest
        // position (12 or 24) is at least 44 pt; the board already scrolls.
        #if os(iOS)
        let firstWidth: CGFloat = 84
        #else
        let firstWidth: CGFloat = 48
        #endif
        let index = fret - (upperFrets ? 13 : 1)
        return firstWidth * pow(2.0, -CGFloat(index) / 12.0)
    }
    private var tuningLabel: String {
        let capo = controller.capoFret == 0 ? ToolkitStrings.text("No capo")
            : ToolkitStrings.format("Capo %@", controller.capoFret.formatted())
        return "\(controller.preset.name) · \(capo)"
    }
    private var strings: [InstrumentString] { controller.preset.strings(capoFret: controller.capoFret).reversed() }

    var body: some View {
        ZStack {
            TunerTheme.background
            #if os(macOS)
            ScrollView { macLayout }
            #else
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(ToolkitStrings.text("Fretboard")).toolkitPageTitle()
                    Text(tuningLabel).foregroundStyle(.secondary)
                    HStack {
                        Picker(ToolkitStrings.text("Root"), selection: $root) {
                            ForEach(NoteName.allCases, id: \.self) { note in
                                Text(note.sharpName).tag(note)
                            }
                        }
                        Picker(ToolkitStrings.text("Scale"), selection: $scale) {
                            ForEach(GuitarScale.allCases) { item in Text(ToolkitStrings.text(item.rawValue)).tag(item) }
                        }
                    }.tunerCard()
                    if strings.isEmpty {
                        Text(ToolkitStrings.text("Choose a tuning with strings on the Tuner page to see the fretboard."))
                            .foregroundStyle(.secondary).tunerCard()
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("\(root.sharpName) \(ToolkitStrings.text(scale.rawValue))").font(.headline)
                                Spacer()
                                ToolkitChoiceGroup(title: "Labels", selection: $showDegrees, values: [false, true]) { Text(ToolkitStrings.text($0 ? "Degrees" : "Notes")) }
                            }
                            Text(scale.intervals.compactMap { NoteName(rawValue: (root.rawValue + $0) % 12)?.sharpName }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                            if controller.capoFret > 0 {
                                Text(ToolkitStrings.text("Frets are relative to the capo; notes show sounding pitch."))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            ToolkitChoiceGroup(title: "Fret range", selection: $upperFrets, values: [false, true]) { Text($0 ? "13–24" : "0–12") }
                            .frame(maxWidth: 200)
                            Text(ToolkitStrings.text("Scroll sideways to explore the fretboard."))
                                .font(.caption).foregroundStyle(.secondary)
                            ScrollView(.horizontal) { board }
                            HStack(spacing: 14) {
                                Label(ToolkitStrings.text("Root"), systemImage: "circle.fill").foregroundStyle(rootColor)
                                Label(ToolkitStrings.text("Scale tone"), systemImage: "circle").foregroundStyle(.secondary)
                            }.font(.caption)
                            Text(selected ?? ToolkitStrings.text("Select a note to hear it"))
                                .font(.caption).foregroundStyle(.secondary)
                            if let message = controller.status.message {
                                Text(ToolkitStrings.text(message)).font(.caption).foregroundStyle(TunerTheme.sharp)
                            }
                        }.tunerCard()
                    }
                }.padding(20).frame(maxWidth: 800).frame(maxWidth: .infinity)
            }
            #endif
        }
        .onChange(of: root) { _, _ in selected = nil }
        .onChange(of: scale) { _, _ in selected = nil }
        .onChange(of: controller.capoFret) { _, _ in selected = nil }
        .onChange(of: controller.preset.id) { _, _ in selected = nil }
    }

    #if os(macOS)
    private var macLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(ToolkitStrings.text("Fretboard")).toolkitPageTitle()
                Text(tuningLabel)
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            HStack(spacing: 12) {
                Picker(ToolkitStrings.text("Root"), selection: $root) { ForEach(NoteName.allCases, id: \.self) { Text($0.sharpName).tag($0) } }.frame(maxWidth: 150)
                Picker(ToolkitStrings.text("Scale"), selection: $scale) { ForEach(GuitarScale.allCases) { Text(ToolkitStrings.text($0.rawValue)).tag($0) } }.frame(maxWidth: 280)
                Spacer()
                ToolkitChoiceGroup(title: "Labels", selection: $showDegrees, values: [false, true]) { Text(ToolkitStrings.text($0 ? "Degrees" : "Notes")) }
            }
            if strings.isEmpty {
                Text(ToolkitStrings.text("Choose a tuning with strings on the Tuner page to see the fretboard.")).foregroundStyle(.secondary)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(root.sharpName) \(ToolkitStrings.text(scale.rawValue))").font(.headline)
                        Text(scale.intervals.compactMap { NoteName(rawValue: (root.rawValue + $0) % 12)?.sharpName }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ToolkitChoiceGroup(title: "Fret range", selection: $upperFrets, values: [false, true]) { Text($0 ? "13–24" : "0–12") }
                }
                ScrollView(.horizontal) { board }.frame(maxWidth: .infinity, alignment: .center)
                HStack {
                    Label(ToolkitStrings.text("Root"), systemImage: "circle.fill").foregroundStyle(rootColor)
                    Label(ToolkitStrings.text("Scale tone"), systemImage: "circle").foregroundStyle(.secondary)
                    Spacer()
                    Text(selected ?? ToolkitStrings.text("Select a note to hear it")).foregroundStyle(.secondary)
                }.font(.caption)
                if controller.capoFret > 0 { Text(ToolkitStrings.text("Frets are relative to the capo; notes show sounding pitch.")).font(.caption).foregroundStyle(.secondary) }
                if let message = controller.status.message { Text(ToolkitStrings.text(message)).font(.caption).foregroundStyle(TunerTheme.sharp) }
            }
            Spacer(minLength: 0)
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    #endif

    private func positionLabel(_ index: Int, _ fret: Int, _ note: Note, _ interval: Int) -> String {
        ToolkitStrings.format("String %@, fret %@, %@, degree %@", (index + 1).formatted(), fret.formatted(),
                              note.description(), GuitarScale.degree(interval))
    }

    private var board: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 38)
                ForEach(displayedFrets, id: \.self) { fret in
                    Text("\(fret)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: fretWidth(fret), height: 28)
                }
            }
            ForEach(Array(strings.enumerated()), id: \.offset) { index, string in
                HStack(spacing: 0) {
                    Text(Note(midiNumber: string.midiNumber).name.sharpName).font(.caption.weight(.medium)).frame(width: 38)
                    ForEach(displayedFrets, id: \.self) { fret in
                        let note = Note(midiNumber: string.midiNumber + fret)
                        let interval = scale.interval(for: note, root: root)
                        ZStack {
                            if fret > 0 {
                                Rectangle().fill(boardColor)
                                Rectangle().fill(lineColor.opacity(0.25))
                                    .frame(width: 2).frame(maxWidth: .infinity, alignment: leftHanded ? .leading : .trailing)
                                if index == strings.count / 2 && [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(fret) {
                                    HStack(spacing: 5) {
                                        Circle().fill(lineColor.opacity(0.25)).frame(width: 6, height: 6)
                                        if fret == 12 || fret == 24 {
                                            Circle().fill(lineColor.opacity(0.25)).frame(width: 6, height: 6)
                                        }
                                    }
                                }
                            } else {
                                Rectangle().fill(lineColor.opacity(0.8)).frame(width: 4)
                                    .frame(maxWidth: .infinity, alignment: leftHanded ? .leading : .trailing)
                            }
                            Rectangle().fill(lineColor.opacity(0.55))
                                .frame(height: 1 + CGFloat(index) * 0.35)
                            if let interval {
                                Button {
                                    selected = positionLabel(index, fret, note, interval)
                                    controller.playReferenceTone(midiNumber: Double(note.midiNumber))
                                } label: {
                                    Text(showDegrees ? GuitarScale.degree(interval) : note.name.sharpName)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.65)
                                        .foregroundStyle(interval == 0 ? TunerTheme.onAccent : Color.primary)
                                        .frame(width: min(32, fretWidth(fret) - 2), height: min(32, fretWidth(fret) - 2))
                                        .background(interval == 0 ? rootColor : toneColor, in: Circle())
                                        .overlay(Circle().strokeBorder(interval == 0 ? Color.clear : lineColor.opacity(0.35), lineWidth: 1))
                                        .frame(width: fretWidth(fret), height: 44)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(positionLabel(index, fret, note, interval))
                            }
                        }.frame(width: fretWidth(fret), height: 44)
                    }
                }
            }
        }.padding(.bottom, 4)
    }
}
