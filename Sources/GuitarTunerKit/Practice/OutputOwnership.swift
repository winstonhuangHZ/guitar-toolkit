import Foundation

/// A short-lived permission to schedule one sound. Route changes and cancellation
/// invalidate the id; an old renderer cannot stop, replace or complete a newer one.
public struct OutputOwnership: Sendable {
    public enum Kind: Sendable { case reference, learning, feedback }
    public struct Lease: Equatable, Sendable {
        public let id: UUID
        public let owner: UUID?
        public let kind: Kind
    }
    public private(set) var active: Lease?
    public init() {}

    public mutating func acquire(owner: UUID?, kind: Kind) -> Lease? {
        guard active == nil || (active?.owner == owner && kind == active?.kind) else { return nil }
        let next = Lease(id: UUID(), owner: owner, kind: kind)
        active = next
        return next
    }

    @discardableResult
    public mutating func release(_ lease: Lease) -> Bool {
        guard active == lease else { return false }
        active = nil
        return true
    }
}

/// Suppress the small *scheduled click*, not every frame in metronome practice.
/// The same host clock and presentation latency are used for scheduling and analysis.
/// This is a conservative near-field mask, not acoustic echo cancellation.
struct ClickExclusion: Sendable {
    private var windows: [ClosedRange<TimeInterval>] = []

    mutating func schedule(at start: TimeInterval, duration: TimeInterval) {
        guard start.isFinite, duration.isFinite, duration > 0 else { return }
        windows.append((start - 0.002)...(start + duration + 0.018))
        if windows.count > 256 { windows.removeFirst(windows.count - 256) }
    }

    mutating func reset() { windows.removeAll(keepingCapacity: true) }

    mutating func suppress(in samples: inout [Float], rate: Double, endingAt end: TimeInterval) {
        guard !windows.isEmpty, rate.isFinite, rate > 0, end.isFinite else { return }
        let start = end - Double(samples.count) / rate
        windows.removeAll { $0.upperBound < start }
        for window in windows where window.lowerBound <= end {
            let lower = max(0, Int(((max(start, window.lowerBound) - start) * rate).rounded(.down)))
            let upper = min(samples.count, Int(((min(end, window.upperBound) - start) * rate).rounded(.up)))
            guard lower < upper else { continue }
            for index in lower..<upper { samples[index] = 0 }
        }
    }
}
