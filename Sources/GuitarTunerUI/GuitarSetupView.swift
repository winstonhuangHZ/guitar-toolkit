import GuitarTunerKit
import SwiftUI

/// The same worksheet is reached from the Mac sidebar and the iOS Practice hub.
struct GuitarSetupView: View {
    let controller: TunerController
    @AppStorage("guitarSetup.bridge") private var bridge = GuitarSetup.Bridge.fixedOrUnknown
    @AppStorage("activeInstrumentProfile") private var profile = ""

    var body: some View {
        let key = GuitarSetup.storageKey(bridge: bridge, profile: profile,
                                         tuning: controller.preset.strings.map(\.midiNumber),
                                         reference: controller.referencePitch)
        ToolkitPage(title: "Guitar Setup") {
            ToolkitSection {
                Picker(ToolkitStrings.text("Bridge type"), selection: $bridge) {
                    ForEach(GuitarSetup.Bridge.allCases, id: \.self) { item in
                        Text(ToolkitStrings.text(item.title)).tag(item)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("setup.screen")
                Text(controller.preset.name + " · " + TunerFormat.referencePitch(controller.referencePitch))
                    .foregroundStyle(.secondary).font(.callout)
            }
            SetupSheet(controller: controller, bridge: bridge, key: key)
                .id(key)
        }
        .buttonStyle(ToolkitButtonStyle())
    }
}

private extension GuitarSetup.Bridge {
    var title: String {
        switch self {
        case .fixedOrUnknown: "Acoustic / unknown"
        case .individual: "Individual saddles"
        case .shared: "Three shared saddles"
        case .tuneOMatic: "Tune-o-matic"
        }
    }
}

private extension GuitarSetup.Stage {

    var title: String {
        switch self {
        case .prepare: "Prepare"
        case .relief: "Neck relief"
        case .action: "String height"
        case .intonation: "Intonation"
        case .recheck: "Recheck"
        }
    }

    var identifier: String {
        switch self {
        case .prepare: "setup.prepare"
        case .relief: "setup.relief"
        case .action: "setup.action"
        case .intonation: "setup.intonation"
        case .recheck: "setup.recheck"
        }
    }
}

private struct SetupSheet: View {
    let controller: TunerController
    let bridge: GuitarSetup.Bridge
    @AppStorage private var data: Data
    @AppStorage private var stage: GuitarSetup.Stage
    @AppStorage("guitarSetup.unit") private var unit = GuitarSetup.Unit.mm
    @State private var tool: InstrumentToolsView.SetupTool?
    @State private var confirmReset = false
    @State private var confirmSnapshot = false

    init(controller: TunerController, bridge: GuitarSetup.Bridge, key: String) {
        self.controller = controller
        self.bridge = bridge
        _data = AppStorage(wrappedValue: Data(), key)
        _stage = AppStorage(wrappedValue: .prepare, key + ".stage")
    }

    private var sheet: GuitarSetup {
        get { (try? JSONDecoder().decode(GuitarSetup.self, from: data)) ?? GuitarSetup() }
        nonmutating set {
            if let stored = try? JSONEncoder().encode(newValue) { data = stored }
        }
    }

    private func field(_ key: WritableKeyPath<GuitarSetup, String>, limit: Int) -> Binding<String> {
        Binding(get: { sheet[keyPath: key] }, set: { sheet[keyPath: key] = String($0.prefix(limit)) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], spacing: 6) {
                ForEach(GuitarSetup.Stage.allCases, id: \.self) { item in
                    Button { stage = item } label: {
                        Text("\(item.rawValue + 1) · \(ToolkitStrings.text(item.title))")
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(ToolkitButtonStyle(prominent: item == stage))
                    .accessibilityAddTraits(stage == item ? .isSelected : [])
                    .accessibilityIdentifier(item.identifier)
                }
            }
            ToolkitSection(title: LocalizedStringKey(stage.title)) {
                switch stage {
                case .prepare: prepare
                case .relief: relief
                case .action: action
                case .intonation: intonation
                case .recheck: recheck
                }
                Divider()
                nextActionHint
                ToolkitActionRow {
                    if let previous = GuitarSetup.Stage(rawValue: stage.rawValue - 1) {
                        Button(ToolkitStrings.text("Previous")) { stage = previous }
                    }
                    if sheet.nextAction(for: stage, bridge: bridge) == .recheckLargeRelief {
                        if stage != .relief {
                            Button(ToolkitStrings.format("Review · %@", ToolkitStrings.text(GuitarSetup.Stage.relief.title))) {
                                stage = .relief
                            }
                            .buttonStyle(ToolkitButtonStyle(prominent: true))
                            .accessibilityIdentifier("setup.review-relief")
                        }
                    } else if let next = GuitarSetup.Stage(rawValue: stage.rawValue + 1) {
                        Button(ToolkitStrings.format("Next · %@", ToolkitStrings.text(next.title))) { stage = next }
                            .buttonStyle(ToolkitButtonStyle(prominent: true))
                            .accessibilityIdentifier("setup.next")
                    }
                }
            }
            ToolkitSection(title: "Setup notes") {
                TextField(ToolkitStrings.text("String gauges, changes and playing feel"), text: field(\.notes, limit: 1500), axis: .vertical)
                    .lineLimit(2...8).textFieldStyle(.roundedBorder)
                Text(ToolkitStrings.text("Saved on this device by profile, tuning, reference pitch and bridge type."))
                    .font(.footnote).foregroundStyle(.secondary)
                Button(ToolkitStrings.text("Clear this worksheet"), role: .destructive) { confirmReset = true }
                    .confirmationDialog(ToolkitStrings.text("Clear these readings, baseline and notes?"), isPresented: $confirmReset) {
                        Button(ToolkitStrings.text("Clear"), role: .destructive) {
                            sheet = GuitarSetup()
                            stage = .prepare
                        }
                        Button(ToolkitStrings.text("Cancel"), role: .cancel) {}
                    }
            }
        }
        .sheet(item: $tool) { selected in
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(ToolkitStrings.text("Done")) { tool = nil }
                        .accessibilityIdentifier("setup.close")
                }.padding()
                InstrumentToolsView(controller: controller, setupTool: selected) { string, cents in
                    sheet.errors[string] = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), cents)
                    tool = nil
                }
            }
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 420)
            #endif
        }
    }

    @ViewBuilder
    private var prepare: some View {
        TextField(ToolkitStrings.text("Guitar name or model"), text: field(\.instrument, limit: 100))
            .textFieldStyle(.roundedBorder)
        Label(ToolkitStrings.text("Capo, feeler gauges, string action ruler and tuner"), systemImage: "ruler")
            .font(.headline)
        Text(ToolkitStrings.text("Choose the bridge above. Use settled strings in your usual gauge, tune to pitch and hold the guitar in playing position. Measure before you adjust anything."))
        Text(ToolkitStrings.text("Follow the maker’s measuring points and limits. If a part resists or you’re unsure, stop and consult a guitar technician."))
        Button(ToolkitStrings.text("Explore string tension")) { tool = .tension }
    }

    @ViewBuilder
    private var relief: some View {
        Text(ToolkitStrings.text("Tune first. Capo fret 1 and hold string 6 at the last fret (fret 22 only if it is the last). Slide a feeler gauge between the metal top of fret 8 and the underside of the string without lifting it."))
        unitPicker
        measurement(.relief, label: "Gap at fret 8", identifier: "setup.gap")
        Text(ToolkitStrings.text("No gap? A straight neck and back-bow can look alike here. Don’t use the truss rod to set string height. Check your model’s instructions before making changes."))
        Text(ToolkitStrings.text("Remove the capo and retune before continuing.")).font(.headline)
    }

    @ViewBuilder
    private var action: some View {
        Text(ToolkitStrings.text("With the strings open and no capo, measure from the top of fret 12 to the underside of each outer string. Don’t compare these readings with specs measured at fret 17."))
        unitPicker
        measurement(.bass, label: "Bass side · fret 12", identifier: "setup.bass")
        measurement(.treble, label: "Treble side · fret 12", identifier: "setup.treble")
        snapshotButton
        switch bridge {
        case .fixedOrUnknown:
            Text(ToolkitStrings.text("Record the heights. Ask a technician to assess the neck and saddle before removing material or changing the bridge."))
        case .individual:
            Text(ToolkitStrings.text("On a height-adjustable bridge, check each saddle against the fretboard radius. Make small changes, then retune and check for buzz."))
        case .shared:
            Text(ToolkitStrings.text("Each barrel supports two strings. Recheck both after a height change and preserve the fretboard curve."))
        case .tuneOMatic:
            Text(ToolkitStrings.text("The thumbwheels control height at each end of the bridge. The individual saddle screws set intonation, not height."))
        }
    }

    @ViewBuilder
    private var intonation: some View {
        Text(ToolkitStrings.text("Tune each open string, then fret at 12 with normal pressure. Repeat the comparison. Enter the difference from a perfect octave in cents: sharp is positive, flat is negative."))
        if controller.preset.supportsSetupMeasurement && controller.capoFret == 0 {
            Button(ToolkitStrings.text("Measure with the tuner")) { tool = .intonation }
                .buttonStyle(ToolkitButtonStyle(prominent: true))
                .accessibilityIdentifier("setup.measure")
        } else {
            Text(ToolkitStrings.text("For microphone readings, choose a six-string guitar tuning in Tuner and set capo to zero. You can still enter readings by hand."))
        }
        if bridge == .shared {
            Text(ToolkitStrings.text("Compare both strings on each barrel: 6 and 5, 4 and 3, 2 and 1. A shared adjustment affects both."))
                .font(.headline)
        }
        Text(ToolkitStrings.text("For six-string guitars. ±2¢ is a working tolerance, not a factory specification."))
            .foregroundStyle(.secondary).font(.callout)
        ForEach([6, 4, 2], id: \.self) { number in
            Divider()
            centsField(number)
            centsField(number - 1)
            if bridge == .shared {
                advice(number)
            }
        }
        if bridge == .fixedOrUnknown {
            Text(ToolkitStrings.text("If the offset persists, have the nut, action and saddle checked. Do not file or shift a fixed saddle."))
        } else {
            Text(ToolkitStrings.text("Retune after every small adjustment and check again. Cents don’t translate directly to screw turns."))
        }
    }

    @ViewBuilder
    private func centsField(_ string: Int) -> some View {
        let name = ToolkitStrings.format("String %@", String(string))
        let value = Binding<String>(
            get: { sheet.errors[string] ?? "" },
            set: { sheet.errors[string] = String($0.prefix(18)) }
        )
        HStack {
            Text(name).font(.headline)
            Spacer()
            TextField("±¢", text: value)
                .textFieldStyle(.roundedBorder).monospacedDigit()
                .frame(maxWidth: 110)
                .accessibilityLabel(name + " (¢)")
            Text("¢")
        }
        if !value.wrappedValue.isEmpty && sheet.cents(string) == nil {
            Text(ToolkitStrings.text("Enter a number between −100 and +100 cents.")).font(.callout)
        } else if bridge != .shared && bridge != .fixedOrUnknown && sheet.cents(string) != nil {
            advice(string)
        }
    }

    private func advice(_ string: Int) -> some View {
        let message: String = switch sheet.advice(for: string, bridge: bridge) {
        case .incomplete: "Enter both readings to compare this pair."
        case .observeOnly: "Record only."
        case .close: "Within ±2¢. Check again after tuning."
        case .compromise: "Compromise needed. Check both strings again; moving one barrel can worsen the other reading."
        case .lengthen: "Sharp. If repeatable, lengthen at the saddle, away from the nut."
        case .shorten: "Flat. If repeatable, shorten at the saddle, towards the nut."
        }
        return Text(ToolkitStrings.text(message)).font(.callout).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var recheck: some View {
        Text(ToolkitStrings.text("Retune, listen for buzz on every fret and try full bends and open chords. Revisit the measurements after each change."))
        if !sheet.instrument.isEmpty { Text(sheet.instrument).font(.headline) }
        ForEach(GuitarSetup.Point.allCases, id: \.self) { point in
            let name: String = switch point {
            case .relief: "Gap at fret 8"
            case .bass: "Bass side · fret 12"
            case .treble: "Treble side · fret 12"
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(ToolkitStrings.text(name)).tunerSectionTitle()
                if let value = sheet.measurement(point) {
                    Text(length(value, in: unit)).toolkitDisplay(.choice)
                } else {
                    Text(ToolkitStrings.text("No valid reading"))
                }
                if let before = sheet.baseline[point] {
                    Text(ToolkitStrings.format("Before: %@", length(before, in: unit)))
                    if let delta = sheet.change(point, in: unit) {
                        Text(ToolkitStrings.format("Change: %@", (delta > 0 ? "+" : "") + formatted(delta) + " " + unit.title))
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
        snapshotButton
    }

    private var nextActionHint: some View {
        let nextAction = sheet.nextAction(for: stage, bridge: bridge)
        let message: String = switch nextAction {
        case .tuneAndMeasure: "Tune to pitch, then grab your capo and feeler gauges to measure neck relief."
        case .measureRelief: "Record a valid neck-relief reading before adjusting the string height or saving a baseline."
        case .verifyZeroRelief: "Recheck for back-bow before making any adjustment. A zero gap alone is not enough to diagnose it."
        case .recheckLargeRelief: "Unusually large gap. Check the units and measure again at pitch. If it is still this large, check your model’s relief spec. If the maker calls for less relief, follow its instructions to reduce it at the truss rod before changing saddle height or intonation. Retune and remeasure. Stop if the rod resists or you are unsure."
        case .measureAction: "Compare the gap with your model’s spec using the same fret positions. If relief is right, remove the capo, retune and measure both outside strings at fret 12."
        case .measureBothHeights: "Enter the bass-side and treble-side heights before changing the bridge."
        case .saveBaseline: "Save these measurements as your baseline. Keep it so you can compare after an adjustment."
        case .retuneAndCheckOctaves: "Retune the open strings, then check the fretted 12th-fret notes for intonation."
        case .completeOctaveReadings: "Check each string twice, then record any missing 12th-fret readings."
        case .recheckSharedSaddles: "Recheck the flagged pairs. One barrel moves both strings, so do not adjust from just one reading."
        case .confirmSaddleDirection: "Repeat the flagged readings. If they agree, follow the direction shown, retune, then measure again."
        case .reviewFixedBridge: "Repeat readings outside ±2¢. If the offset persists, note it for a guitar technician instead of altering the fixed saddle."
        case .recheckPlayingFeel: "Retune and play across the neck. If it feels and sounds right, keep your notes and stop there."
        case .finishMeasurements: "Return to neck relief or string height to fill in any missing or invalid readings."
        }
        return VStack(alignment: .leading, spacing: 4) {
            Label(ToolkitStrings.text("Recommended next"), systemImage: "arrow.right.circle")
                .font(.headline)
            Text(ToolkitStrings.text(message)).font(.callout)
            if nextAction == .recheckLargeRelief {
                Text(ToolkitStrings.text("For comparison, Fender’s Stratocaster guide lists 0.20–0.30 mm with this method. Use your guitar’s spec, not this example."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("setup.next-action")
    }

    private var snapshotButton: some View {
        Button(ToolkitStrings.text("Save current measurements as baseline")) {
            if sheet.baseline.isEmpty { _ = sheet.snapshot() }
            else { confirmSnapshot = true }
        }
        .disabled(!sheet.canSnapshot)
        .confirmationDialog(ToolkitStrings.text("Replace your previous baseline?"), isPresented: $confirmSnapshot) {
            Button(ToolkitStrings.text("Replace baseline"), role: .destructive) { _ = sheet.snapshot() }
            Button(ToolkitStrings.text("Cancel"), role: .cancel) {}
        }
    }

    private var unitPicker: some View {
        ToolkitChoiceGroup(title: "Measurement unit", selection: $unit, values: GuitarSetup.Unit.allCases) { item in
            Text(item.title)
        }
    }

    @ViewBuilder
    private func measurement(_ point: GuitarSetup.Point, label: String, identifier: String) -> some View {
        let input = Binding<String>(get: {
            guard let entry = sheet.readings[point] else { return "" }
            if entry.unit == unit { return entry.text }
            return entry.value(in: unit).map(formatted) ?? ""
        }, set: { sheet.readings[point] = .init(String($0.prefix(18)), unit: unit) })
        VStack(alignment: .leading, spacing: 6) {
            Text(ToolkitStrings.text(label)).font(.headline)
            HStack {
                TextField("—", text: input)
                    .textFieldStyle(.roundedBorder)
                    .font(.title2.monospacedDigit())
                    .accessibilityLabel(ToolkitStrings.text(label) + " (" + unit.title + ")")
                    .accessibilityIdentifier(identifier)
                Text(unit.title).monospacedDigit()
            }
            if let value = sheet.measurement(point) {
                Text(length(value, in: unit.alternative)).font(.callout).foregroundStyle(.secondary)
            } else if let entry = sheet.readings[point], !entry.text.isEmpty {
                Text(ToolkitStrings.text(point == .relief
                    ? "Check the gap and unit. Enter 0 to 5 mm or equivalent."
                    : "Check the height and unit. Enter more than 0 and at most 20 mm or equivalent."))
                    .font(.callout)
            }
        }
    }

    private func formatted(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...4)))
    }

    private func length(_ mm: Double, in unit: GuitarSetup.Unit) -> String {
        formatted(mm / unit.millimetres) + " " + unit.title
    }
}

private extension GuitarSetup.Unit {
    var title: String { self == .mm ? "mm" : ToolkitStrings.text("64ths of an inch") }
}
