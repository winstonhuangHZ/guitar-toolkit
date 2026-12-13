import Foundation

#if canImport(AVFoundation)
import AVFoundation
#endif

/// One monotonic clock for capture, practice boundaries and playback recovery.
/// Audio host time and Dispatch uptime exclude sleep; never mix these with a wall clock.
public enum CaptureClock {
    public static var now: TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}

/// A sample cursor, not a timer tick. Times describe the end of the last input block.
public struct AudioCaptureStamp: Equatable, Sendable {
    public let generation: UInt64
    public let endSample: UInt64
    public let endTime: TimeInterval
    public let sampleRate: Double
    public let droppedBlocks: UInt64

    public func isAfter(_ previous: Self?) -> Bool {
        guard let previous else { return true }
        return generation == previous.generation
            ? endSample > previous.endSample && endTime > previous.endTime
            : generation > previous.generation
    }
}

/// Single-producer / single-consumer buffer. The tap never waits for the reader.
/// One snapshot supplies *all* consumers; no FFT or analysis runs under this lock.
public final class AudioSampleRingBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Float]
    private let size: Int
    private var writeIndex = 0
    private var filledCount = 0
    private var storedSampleRate: Double
    private var source: UInt64 = 0
    private var generation: UInt64 = 0
    private var endSample: UInt64 = 0
    private var endTime: TimeInterval = 0
    private var droppedBlocks: UInt64 = 0
    private var downmixScratch: [Float]

    public init(capacity: Int = 1 << 16, sampleRate: Double = 44_100) {
        size = max(capacity, 1024)
        storage = [Float](repeating: 0, count: size)
        downmixScratch = [Float](repeating: 0, count: size)
        storedSampleRate = sampleRate
    }

    public var capacity: Int { size }
    public var availableSampleCount: Int { lock.withLock { filledCount } }
    public var sampleRate: Double { lock.withLock { storedSampleRate } }
    public var currentGeneration: UInt64 { lock.withLock { generation } }
    public var latestStamp: AudioCaptureStamp? {
        lock.withLock { filledCount == 0 ? nil : stampLocked }
    }
    private var stampLocked: AudioCaptureStamp {
        AudioCaptureStamp(generation: generation, endSample: endSample, endTime: endTime,
                          sampleRate: storedSampleRate, droppedBlocks: droppedBlocks)
    }

    /// A new input graph invalidates its predecessor's tap *and* queued results.
    @discardableResult
    public func reset(sampleRate: Double) -> UInt64 {
        lock.withLock {
            source &+= 1
            storedSampleRate = sampleRate
            droppedBlocks = 0
            discardLocked()
            return source
        }
    }

    /// A profile/ownership change drops old PCM and results but keeps the current tap.
    @discardableResult
    public func discardPriorSamples() -> UInt64 {
        lock.withLock {
            discardLocked()
            return generation
        }
    }

    private func discardLocked() {
        generation &+= 1
        writeIndex = 0
        filledCount = 0
        endSample = 0
        endTime = 0
    }

    @discardableResult
    public func append(_ samples: UnsafeBufferPointer<Float>, source token: UInt64? = nil,
                       endTime: TimeInterval = CaptureClock.now, dropped: UInt64 = 0) -> Bool {
        guard let base = samples.baseAddress, !samples.isEmpty, endTime.isFinite, lock.try() else { return false }
        defer { lock.unlock() }
        guard token == nil || token == source else { return false }
        return appendLocked(base, count: samples.count, endTime: endTime, dropped: dropped)
    }

    private func appendLocked(_ base: UnsafePointer<Float>, count: Int, endTime: TimeInterval,
                              dropped: UInt64) -> Bool {
        // A gap cannot be spliced into the middle of a valid analysis window.
        guard endSample == 0 || endTime > self.endTime else { return false }
        if dropped > 0 || (filledCount > 0 && storedSampleRate > 0
            && endTime - self.endTime - Double(count) / storedSampleRate > 0.1) {
            filledCount = 0
            writeIndex = 0
        }
        droppedBlocks &+= dropped
        endSample &+= UInt64(count)
        self.endTime = endTime
        let n = min(count, size)
        let tail = base.advanced(by: count - n)
        storage.withUnsafeMutableBufferPointer { dst in
            let first = min(n, dst.count - writeIndex)
            dst.baseAddress!.advanced(by: writeIndex).update(from: tail, count: first)
            if first < n { dst.baseAddress!.update(from: tail.advanced(by: first), count: n - first) }
        }
        writeIndex = (writeIndex + n) % size
        filledCount = min(filledCount + n, size)
        return true
    }

    /// Samples and metadata have the same endpoint even if another write arrives
    /// immediately after this call. A duplicate does not touch the destination.
    public func snapshot(count requested: Int, after previous: AudioCaptureStamp? = nil,
                         into destination: inout [Float]) -> AudioCaptureStamp? {
        guard requested > 0 else { return nil }
        lock.lock()
        defer { lock.unlock() }
        let count = min(requested, filledCount)
        guard count > 0, stampLocked.isAfter(previous) else { return nil }
        if destination.count != count { destination = [Float](repeating: 0, count: count) }
        let start = (writeIndex - count + size) % size
        storage.withUnsafeBufferPointer { src in
            destination.withUnsafeMutableBufferPointer { dst in
                let first = min(count, src.count - start)
                dst.baseAddress!.update(from: src.baseAddress!.advanced(by: start), count: first)
                if count > first { dst.baseAddress!.advanced(by: first).update(from: src.baseAddress!, count: count - first) }
            }
        }
        return stampLocked
    }

    @discardableResult
    public func latest(count requested: Int, into destination: inout [Float]) -> Int {
        snapshot(count: requested, into: &destination) == nil ? 0 : destination.count
    }
}

#if canImport(AVFoundation)
extension AudioSampleRingBuffer {
    /// A producer belongs to exactly one installed tap. Only its real-time callback
    /// writes pendingDrops. Publish the counter on the next successful write; no
    /// extra lock, allocation or logging on the failure path.
    final class TapWriter: @unchecked Sendable {
        let source: UInt64
        private var pendingDrops: UInt64 = 0

        init(source: UInt64) { self.source = source }

        func write(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime, to ring: AudioSampleRingBuffer) {
            let rate = buffer.format.sampleRate
            let endTime = time.isHostTimeValid && rate > 0
                ? AVAudioTime.seconds(forHostTime: time.hostTime) + Double(buffer.frameLength) / rate
                : CaptureClock.now
            if ring.append(buffer, source: source, endTime: endTime, dropped: pendingDrops) {
                pendingDrops = 0
            } else {
                pendingDrops &+= 1
            }
        }
    }

    @discardableResult
    public func append(_ buffer: AVAudioPCMBuffer, source token: UInt64? = nil,
                       endTime: TimeInterval = CaptureClock.now, dropped: UInt64 = 0) -> Bool {
        guard let channels = buffer.floatChannelData else { return false }
        let frames = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        guard frames > 0, channelCount > 0 else { return false }
        if channelCount == 1 {
            return append(UnsafeBufferPointer(start: channels[0], count: frames),
                          source: token, endTime: endTime, dropped: dropped)
        }
        guard endTime.isFinite, lock.try() else { return false }
        defer { lock.unlock() }
        guard token == nil || token == source else { return false }
        // Preallocated downmix. Only the retained suffix matters, even for unusually
        // large devices. Keep the established arithmetic mean until measured on hardware.
        let count = min(frames, size)
        let offset = frames - count
        let interleaved = buffer.format.isInterleaved
        downmixScratch.withUnsafeMutableBufferPointer { scratch in
            for index in 0..<count {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += interleaved ? channels[0][(offset + index) * channelCount + channel]
                                       : channels[channel][offset + index]
                }
                scratch[index] = sum / Float(channelCount)
            }
        }
        let written = downmixScratch.withUnsafeBufferPointer { samples in
            appendLocked(samples.baseAddress!, count: count, endTime: endTime, dropped: dropped)
        }
        if written { endSample &+= UInt64(frames - count) }
        return written
    }
}
#endif
