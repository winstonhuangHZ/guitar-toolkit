import Foundation

/// Measurements are observations, never factory specifications or instructions to turn a screw.
public struct GuitarSetup: Codable, Equatable, Sendable {
    public enum Bridge: String, CaseIterable, Codable, Sendable {
        case fixedOrUnknown, individual, shared, tuneOMatic
    }

    public enum Unit: String, CaseIterable, Codable, Sendable {
        case mm, sixtyFourths

        public var millimetres: Double { self == .mm ? 1 : 25.4 / 64 }
        public var alternative: Self { self == .mm ? .sixtyFourths : .mm }
    }

    public enum Point: String, Codable, CaseIterable, Sendable {
        case relief, bass, treble
    }

    public enum Advice: Equatable, Sendable {
        case incomplete, observeOnly, close, compromise, lengthen, shorten
    }

    /// Retain exactly what the user entered. Rendering in the other unit must not
    /// round the source measurement or reinterpret an entry that is still being typed.
    public struct Entry: Codable, Equatable, Sendable {
        public var text: String
        public var unit: Unit

        public init(_ text: String = "", unit: Unit = .mm) {
            self.text = text
            self.unit = unit
        }

        public var mm: Double? {
            guard let value = GuitarSetup.number(text), value >= 0 else { return nil }
            let result = value * unit.millimetres
            return result.isFinite ? result : nil
        }

        public func value(in target: Unit) -> Double? {
            mm.map { $0 / target.millimetres }
        }
    }

    public var instrument = ""
    public var notes = ""
    public var readings: [Point: Entry] = [:]
    public private(set) var baseline: [Point: Double] = [:]
    /// Physical string numbers, 6 (bass side) to 1 (treble side). Never MIDI numbers.
    public var errors: [Int: String] = [:]
    public init() {}

    public static func storageKey(bridge: Bridge, profile: String, tuning: [Int], reference: Double) -> String {
        let pitches = tuning.map(String.init).joined(separator: "-")
        return "guitarSetup.v1.\(bridge.rawValue).\(profile).\(pitches).\(reference)"
    }

    /// Accept decimal point or comma, but no grouping, scientific notation or nonfinite values.
    public static func number(_ text: String) -> Double? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-")
        guard !clean.isEmpty, clean.count <= 12,
              clean.allSatisfy({ "0123456789.+-".contains($0) }),
              let value = Double(clean), value.isFinite else { return nil }
        return value
    }

    public func measurement(_ point: Point) -> Double? {
        guard let mm = readings[point]?.mm, point == .relief || mm > 0 else { return nil }
        // Input sanity limits only; neither bound is a suggested target.
        return (0...(point == .relief ? 5.0 : 20.0)).contains(mm) ? mm : nil
    }

    public var canSnapshot: Bool {
        Point.allCases.allSatisfy { measurement($0) != nil }
    }

    @discardableResult
    public mutating func snapshot() -> Bool {
        guard canSnapshot else { return false }
        for point in Point.allCases { baseline[point] = measurement(point) }
        return true
    }

    public func change(_ point: Point, in unit: Unit = .mm) -> Double? {
        guard let before = baseline[point], let now = measurement(point) else { return nil }
        return (now - before) / unit.millimetres
    }

    public func cents(_ string: Int) -> Double? {
        guard (1...6).contains(string), let text = errors[string], let value = Self.number(text),
              abs(value) <= 100 else { return nil }
        return value
    }

    /// Only suggest a direction when every string on that saddle agrees.
    /// Opposite errors must never cancel into a false "in tune" result.
    public func advice(for string: Int, bridge: Bridge) -> Advice {
        guard let first = cents(string) else { return .incomplete }
        guard bridge != .fixedOrUnknown else { return .observeOnly }
        func direction(_ value: Double) -> Advice {
            if abs(value) <= 2 { return .close }
            return value > 0 ? .lengthen : .shorten
        }
        let primary = direction(first)
        if bridge == .shared {
            let partner = string.isMultiple(of: 2) ? string - 1 : string + 1
            guard let other = cents(partner) else { return .incomplete }
            if direction(other) != primary { return .compromise }
        }
        return primary
    }
}

public extension TuningPreset {
    var supportsSetupMeasurement: Bool {
        strings.count == 6 && (instrument == "Guitar" || instrument == "Custom")
    }
}
