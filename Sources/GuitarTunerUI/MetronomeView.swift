import GuitarTunerKit
import SwiftUI

/// Metronome page: time signature (including odd metres), tempo, accents and a visual
/// beat indicator. Timing comes from the audio engine.
public struct MetronomeView: View {
    @Bindable public var controller: TunerController
    @State private var tapTimes: [TimeInterval] = []

    public init(controller: TunerController) {
        self.controller = controller
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { beatCard; tempoCard }
                            .frame(minWidth: 330, maxWidth: .infinity)
                        VStack(spacing: 16) { patternCard; optionsCard }
                            .frame(minWidth: 260, maxWidth: .infinity)
                    }
                    VStack(spacing: 16) {
                        beatCard
                        tempoCard
                        patternCard
                        optionsCard
                    }
                }
            }
            .padding(TunerTheme.pageInset)
            .frame(maxWidth: 950)
            .frame(maxWidth: .infinity)
        }
        .background(TunerTheme.background)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ToolkitStrings.text("Metronome"))
                    .toolkitPageTitle()
                Text(controller.metronomePattern.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                controller.toggleMetronome()
            } label: {
                Label(
                    ToolkitStrings.text(controller.isMetronomeRunning ? "Stop" : "Start"),
                    systemImage: controller.isMetronomeRunning ? "stop.fill" : "play.fill"
                )
            }
            .buttonStyle(ToolkitButtonStyle(prominent: !controller.isMetronomeRunning))
        }
    }

    private var beatCard: some View {
        MetronomeReadout(controller: controller)
            .tunerCard()
    }

    private var patternCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ToolkitStrings.text("Time signature")).tunerSectionTitle()
                Spacer()
                Text(ToolkitStrings.text("odd metres come with their usual groupings"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            #if os(macOS)
            Picker(ToolkitStrings.text("Time signature"), selection: Binding(get: { controller.metronomePattern.id }, set: { id in
                if let pattern = MetronomePattern.all.first(where: { $0.id == id }) { controller.setMetronomePattern(pattern) }
            })) {
                ForEach(MetronomePattern.all) { pattern in
                    Text("\(pattern.timeSignature) · \(pattern.name)").tag(pattern.id)
                }
            }
            .pickerStyle(.menu)
            Text(ToolkitStrings.format("Grouping: %@", controller.metronomePattern.grouping.map(String.init).joined(separator: "+")))
                .font(.caption).foregroundStyle(.secondary)
            #else
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 92), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(MetronomePattern.all) { pattern in
                    Button {
                        controller.setMetronomePattern(pattern)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pattern.timeSignature)
                                .font(.system(.headline, design: .rounded))
                            if pattern.grouping.count > 1 {
                                Text(pattern.grouping.map(String.init).joined(separator: "+"))
                                    .font(.caption2.monospacedDigit())
                            } else {
                                Text(pattern.name)
                                    .font(.caption2)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    pattern.id == controller.metronomePattern.id
                                        ? TunerTheme.accent
                                        : TunerTheme.subtleFill
                                )
                        )
                        .foregroundStyle(
                            pattern.id == controller.metronomePattern.id ? TunerTheme.onAccent : Color.primary
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(pattern.id == controller.metronomePattern.id ? .isSelected : [])
                }
            }
            #endif
        }
        .tunerCard()
    }

    private var tempoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ToolkitStrings.text("Tempo")).tunerSectionTitle()
            ToolkitActionRow {
                Button(ToolkitStrings.text("Tap")) { tapped() }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Button("−") { controller.setMetronomeTempo(controller.metronomeTempo - 1) }
                    .accessibilityLabel(ToolkitStrings.text("Decrease tempo"))
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Button("+") { controller.setMetronomeTempo(controller.metronomeTempo + 1) }
                    .accessibilityLabel(ToolkitStrings.text("Increase tempo"))
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
                Button("90 BPM") { controller.setMetronomeTempo(90) }
                    .buttonStyle(ToolkitButtonStyle())
                    .controlSize(.small)
            }
            Slider(
                value: Binding(
                    get: { controller.metronomeTempo },
                    // Rounding keeps 1 BPM increments without creating a native tick mark per value.
                    set: { controller.setMetronomeTempo($0.rounded()) }
                ),
                in: MetronomePattern.minimumTempo...MetronomePattern.maximumTempo
            )
            .tint(TunerTheme.accent)
            .accessibilityLabel(ToolkitStrings.text("Tempo"))
            .accessibilityValue("\(Int(controller.metronomeTempo.rounded())) BPM")

            Text(tempoHint)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .tunerCard()
    }

    private var optionsCard: some View {
        DisclosureGroup(ToolkitStrings.text("Playback options")) {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(
                    ToolkitStrings.text("Accent the downbeat and group starts"),
                    isOn: Binding(
                        get: { controller.metronomeAccentsEnabled },
                        set: { controller.setMetronomeAccents($0) }
                    )
                )
                .toggleStyle(ToolkitToggleStyle())

                HStack {
                    Text(ToolkitStrings.text("Volume")).tunerSectionTitle()
                    Slider(
                        value: Binding(
                            get: { controller.metronomeVolume },
                            set: { controller.setMetronomeVolume($0) }
                        ),
                        in: 0...1
                    )
                    .tint(TunerTheme.inTune)
                    .accessibilityLabel(ToolkitStrings.text("Metronome volume"))
                }
            }
            .padding(.top, 12)
        }
        .tunerCard()
    }

    // MARK: - Helpers

    private var tempoHint: String {
        let pattern = controller.metronomePattern
        let noteName: String = switch pattern.noteValue {
        case 4: ToolkitStrings.text("quarter notes")
        case 8: ToolkitStrings.text("eighth notes")
        default: ToolkitStrings.format("1/%@ notes", pattern.noteValue.formatted())
        }
        let barSeconds = pattern.beatDuration(tempo: controller.metronomeTempo) * Double(pattern.beats)
        return ToolkitStrings.format("Tempo counts %@; one bar takes %.2f s.", noteName, barSeconds)
    }

    private func tapped() {
        let now = Date().timeIntervalSince1970
        tapTimes.append(now)
        if tapTimes.count > 6 { tapTimes.removeFirst(tapTimes.count - 6) }
        guard tapTimes.count >= 2 else { return }
        let intervals = zip(tapTimes.dropFirst(), tapTimes).map { $0 - $1 }
        let average = intervals.reduce(0, +) / Double(intervals.count)
        guard average > 0.15, average < 3 else { return }
        controller.setMetronomeTempo(60 / average)
    }
}

/// Confines beat updates to the readout.
private struct MetronomeReadout: View {
    let controller: TunerController

    var body: some View {
        let beat = controller.isMetronomeRunning ? controller.lastBeat : nil
        let pattern = controller.metronomePattern
        VStack(spacing: 14) {
            #if os(macOS)
            ViewThatFits(in: .horizontal) {
                pulseRow(pattern: pattern, activeBeat: beat?.beatNumber, compact: false)
                pulseRow(pattern: pattern, activeBeat: beat?.beatNumber, compact: true)
            }
            .frame(maxWidth: .infinity)
            #else
            HStack(spacing: 10) {
                ForEach(0..<pattern.beats, id: \.self) { index in
                    let accent = pattern.accent(atTick: index * pattern.subdivision)
                    let size: CGFloat = accent == .downbeat || accent == .groupStart ? 18 : 13
                    Circle()
                        .fill(beat?.beatNumber == index + 1 ? TunerTheme.inTune : TunerTheme.track)
                        .frame(width: size, height: size)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            #endif

            Text("\(controller.metronomeTempo.rounded(), specifier: "%.0f") BPM")
                .toolkitDisplay()
                .multilineTextAlignment(.center)

            Text(beat.map { ToolkitStrings.format("bar %@ · beat %@", $0.barNumber.formatted(), $0.beatNumber.formatted()) }
                 ?? (controller.isMetronomeRunning ? "—" : ToolkitStrings.text("stopped")))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    #if os(macOS)
    /// Carry over the web pulse treatment: steady resting dots and a separated ring
    /// around the sounding beat. The outline does not move the other dots.
    private func pulseRow(pattern: MetronomePattern, activeBeat: Int?, compact: Bool) -> some View {
        HStack(spacing: compact ? 7 : 11) {
            ForEach(0..<pattern.beats, id: \.self) { index in
                let accent = pattern.accent(atTick: index * pattern.subdivision)
                let prominent = accent == .downbeat || accent == .groupStart
                let active = activeBeat == index + 1
                let diameter: CGFloat = prominent ? (compact ? 14 : 18) : (compact ? 9 : 12)
                Circle()
                    .fill(active ? TunerTheme.accent : Color.primary.opacity(0.14))
                    .frame(width: diameter, height: diameter)
                    .overlay {
                        if active {
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.65), lineWidth: 2)
                                .padding(-4)
                        }
                    }
            }
        }
        // Reserve space for the ring above and below, even when stopped.
        .frame(height: 26)
        .padding(.horizontal, 4)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityHidden(true)
    }
    #endif
}
