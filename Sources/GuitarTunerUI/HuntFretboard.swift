import GuitarTunerKit
import SwiftUI

/// A single fretboard surface with independent, accessible position buttons.
struct HuntFretboard: View {
    let strings: [InstrumentString]
    let visibleStrings: [Int]
    let frets: ClosedRange<Int>
    let leftHanded: Bool
    let showMarkers: Bool
    let note: String
    let found: Set<HuntRound.Position>
    let wrong: HuntRound.Position?
    let marked: HuntRound.Position?
    let interactive: Bool
    let onSelect: (HuntRound.Position) -> Void

    private let rowHeight: CGFloat = 44
    private let labelWidth: CGFloat = 46

    private struct Column: Identifiable {
        let fret: Int
        let start: CGFloat
        let width: CGFloat

        var id: Int { fret }
        var center: CGFloat { start + width / 2 }
        var end: CGFloat { start + width }
    }

    private var columns: [Column] {
        let ordered = leftHanded ? Array(frets.reversed()) : Array(frets)
        let firstFret = max(1, frets.lowerBound)
        var start: CGFloat = 0
        return ordered.map { fret in
            // Keep the familiar narrowing spacing while preserving touch targets.
            let width: CGFloat = fret == 0 ? 48 : max(44, 88 * pow(2, -CGFloat(fret - firstFret) / 12))
            let column = Column(fret: fret, start: start, width: width)
            start += width
            return column
        }
    }

    var body: some View {
        let columns = columns
        let width = columns.last?.end ?? 0
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 4) {
                if showMarkers {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: labelWidth, height: 1)
                        ForEach(columns) { column in
                            Text(column.fret.formatted())
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: column.width)
                                .accessibilityHidden(true)
                        }
                    }
                }
                VStack(spacing: 0) {
                    ForEach(visibleStrings, id: \.self) { string in
                        HStack(spacing: 0) {
                            Text(showMarkers ? strings[string].noteName : (string + 1).formatted())
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(width: labelWidth, alignment: .leading)
                                .accessibilityHidden(true)
                            ForEach(columns) { column in
                                positionButton(string: string, column: column)
                            }
                        }
                    }
                }
                .background(alignment: .trailing) {
                    surface(columns: columns)
                        .frame(width: width, height: rowHeight * CGFloat(visibleStrings.count))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(8)
        }
        .tunerInset()
    }

    private func surface(columns: [Column]) -> some View {
        Canvas { context, size in
            let fretted = columns.filter { $0.fret > 0 }
            if let first = fretted.first, let last = fretted.last {
                let board = CGRect(x: first.start, y: 3, width: last.end - first.start, height: size.height - 6)
                let outline = Path(roundedRect: board, cornerRadius: 4)
                context.fill(outline, with: .linearGradient(
                    Gradient(colors: [TunerTheme.surface, TunerTheme.canvas]),
                    startPoint: CGPoint(x: 0, y: board.minY), endPoint: CGPoint(x: 0, y: board.maxY)
                ))
                context.stroke(outline, with: .color(Color.primary.opacity(0.3)), lineWidth: 1)

                for column in fretted {
                    let edge = leftHanded ? column.start : column.end
                    drawBar(in: context, x: edge, board: board, opacity: 0.42, width: 2)
                    if showMarkers, [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(column.fret) {
                        let middle = board.midY
                        let double = column.fret == 12 || column.fret == 24
                        let offsets: [CGFloat] = double ? [-10, 10] : [0]
                        for offset in offsets {
                            let dot = CGRect(x: column.center + offset - 3, y: middle - 3, width: 6, height: 6)
                            context.fill(Path(ellipseIn: dot), with: .color(Color.primary.opacity(0.3)))
                        }
                    }
                }
                if let open = columns.first(where: { $0.fret == 0 }) {
                    let edge = leftHanded ? open.start : open.end
                    drawBar(in: context, x: edge, board: board, opacity: 0.8, width: 5)
                }
            }

            for (row, string) in visibleStrings.enumerated() {
                let y = (CGFloat(row) + 0.5) * rowHeight
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                let weight = 0.9 + 1.35 * CGFloat(string) / CGFloat(max(1, strings.count - 1))
                context.stroke(line, with: .color(Color.primary.opacity(0.56)), lineWidth: weight)
            }
        }
    }

    private func drawBar(in context: GraphicsContext, x: CGFloat, board: CGRect, opacity: Double, width: CGFloat) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: board.minY))
        path.addLine(to: CGPoint(x: x, y: board.maxY))
        context.stroke(path, with: .color(Color.primary.opacity(opacity)), lineWidth: width)
    }

    private func positionButton(string: Int, column: Column) -> some View {
        let position = HuntRound.Position(string: string, fret: column.fret)
        let wasFound = found.contains(position)
        let isWrong = wrong == position
        let isMarked = marked == position
        return Button { onSelect(position) } label: {
            HuntPositionMarker(
                text: wasFound ? note : nil,
                wrong: isWrong,
                marked: isMarked,
                open: column.fret == 0,
                interactive: interactive
            )
            .frame(width: column.width, height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ToolkitStrings.format("String %@, fret %@", (string + 1).formatted(), column.fret.formatted()))
        .accessibilityValue(wasFound ? ToolkitStrings.format("Found %@", note) : isMarked
            ? ToolkitStrings.text("Target position") : isWrong ? ToolkitStrings.text("Incorrect") : "")
        .disabled(!interactive)
    }
}

private struct HuntPositionMarker: View {
    let text: String?
    let wrong: Bool
    let marked: Bool
    let open: Bool
    let interactive: Bool
    @State private var hovered = false

    var body: some View {
        ZStack {
            if let text {
                Circle().fill(TunerTheme.accent)
                Text(text).font(.caption.weight(.bold)).foregroundStyle(TunerTheme.onAccent)
            } else if marked {
                Circle().fill(TunerTheme.accent)
                Image(systemName: "diamond.fill").font(.caption2).foregroundStyle(TunerTheme.onAccent)
            } else if wrong {
                Circle().fill(TunerTheme.surface)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.5))
                Image(systemName: "xmark").font(.caption.weight(.semibold))
            } else if hovered && interactive {
                Circle().fill(TunerTheme.surface)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.5))
            } else if open {
                Circle().fill(TunerTheme.canvas)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.25))
                    .frame(width: 13, height: 13)
            }
        }
        .frame(width: 28, height: 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}
