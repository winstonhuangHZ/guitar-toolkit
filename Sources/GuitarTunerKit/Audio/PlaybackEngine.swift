import Foundation

#if canImport(AVFoundation)
import AVFoundation
#endif

/// One scheduled beat, delivered when its audio host time arrives.
public struct MetronomeBeat: Sendable, Equatable {
    public var tickIndex: Int
    public var accent: MetronomeAccent
    /// Host time the click is scheduled for.
    public var hostTime: UInt64
    /// Seconds between ticks.
    public var duration: Double
    public var beatNumber: Int
    public var barNumber: Int
}

/// Plays reference tones and the metronome.
///
/// Two deliberate choices:
///
/// - `AVAudioPlayerNode` with pre-rendered buffers, not a source node with a render
///   callback. Scheduling needs no Swift closure on the audio thread, which is the class
///   of bug that crashed this app once already: a closure created inside a `@MainActor`
///   method inherits main-actor isolation, and AVFAudio calling it from its own thread
///   trips a runtime assertion.
/// - All of it runs on the main actor. Timing accuracy does not come from the timer — it
///   comes from the sample times handed to `scheduleBuffer(at:)`, so a main-thread timer
///   waking up a few hundred milliseconds early or late changes nothing.
@MainActor
final class PlaybackEngine {
    #if canImport(AVFoundation)
    private var player = AVAudioPlayerNode() // click bus only
    private var referencePlayer = AVAudioPlayerNode()
    private var playingID: UUID?
    private var completion: CheckedContinuation<Void, Error>?
    var onReferenceBoundary: ((TimeInterval) -> Void)?
    var onClickScheduled: ((TimeInterval, TimeInterval) -> Void)?
    var onClickReset: (() -> Void)?
    private var accentClick: AVAudioPCMBuffer?
    private var plainClick: AVAudioPCMBuffer?
    private var bufferFormat: AVAudioFormat?
    private var timer: Timer?
    private var connectedSampleRate: Double?
    #endif

    private var clock = MetronomeClock()
    private var nextTickSampleTime: Double = 0
    private var pendingBeats: [MetronomeBeat] = []
    private var presentationTask: Task<Void, Never>?
    private var accentsEnabled = true
    private var volume: Double = 0.7

    private(set) var isMetronomeRunning = false
    // Allow for output latency, room decay and the trailing analysis window.
    private let inputRecoverySeconds = 0.3
    private var inputRecoveryUntil: TimeInterval = 0

    func canContaminateInput(at time: TimeInterval) -> Bool {
        isMetronomeRunning || time <= inputRecoveryUntil
    }
    /// Called on the main actor as each scheduled click comes due.
    var onBeat: ((MetronomeBeat) -> Void)?

    init() {}

    #if canImport(AVFoundation)
    /// Attaches the player node and renders the click sounds.
    func attach(to engine: AVAudioEngine, sampleRate: Double) {
        // Prefer the rate we were handed, then the output hardware, then a sane default.
        // Returning early on 0 Hz is what silenced playback: before the graph is prepared
        // the mixer can still report no format at all.
        let rate = [sampleRate, engine.outputNode.outputFormat(forBus: 0).sampleRate, 48_000]
            .first { $0 > 0 } ?? 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        TunerLog.trace("playback attached at \(rate) Hz")
        if referencePlayer.engine == nil {
            engine.attach(referencePlayer)
            engine.connect(referencePlayer, to: engine.mainMixerNode, format: format)
        } else if connectedSampleRate != rate {
            stopTone()
            engine.disconnectNodeOutput(referencePlayer)
            engine.connect(referencePlayer, to: engine.mainMixerNode, format: format)
        }
        // Reference amplitude is baked into the render. A muted click bus must
        // never cause a silent ear-training question to be marked as heard.
        referencePlayer.volume = 1
        if player.engine == nil {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            connectedSampleRate = rate
        } else if connectedSampleRate != rate {
            // A device change moves the hardware rate; the clicks have to be re-rendered
            // and the connection re-made, or they play back at the wrong pitch.
            engine.disconnectNodeOutput(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            connectedSampleRate = rate
        }
        bufferFormat = format
        accentClick = Self.makeBuffer(
            samples: ToneSynthesizer.click(accented: true, sampleRate: rate),
            format: format
        )
        plainClick = Self.makeBuffer(
            samples: ToneSynthesizer.click(accented: false, sampleRate: rate),
            format: format
        )
        player.volume = Float(volume)
    }

    func detach(from engine: AVAudioEngine) {
        stopAll()
        if player.engine === engine { engine.detach(player) }
        if referencePlayer.engine === engine { engine.detach(referencePlayer) }
        connectedSampleRate = nil
        bufferFormat = nil
        player = AVAudioPlayerNode()
        referencePlayer = AVAudioPlayerNode()
    }

    /// The callback is constructed outside the main actor. AVFAudio may invoke it
    /// from a render thread, including after a stop. Never touch the node there.
    private nonisolated static func didPlay(_ engine: PlaybackEngine, id: UUID)
        -> @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void {
        { [weak engine] _ in engine?.enqueueRenderedCompletion(id: id) }
    }

    /// Isolate the main-queue hop from the nonisolated AVFAudio callback.
    /// Only the dispatched block, not the callback, may assert the main actor.
    private nonisolated func enqueueRenderedCompletion(id: UUID) {
        DispatchQueue.main.async { [weak self] in self?.finish(id: id, played: true) }
    }

    func playTone(_ samples: [Float], id: UUID, sampleRate: Double) async throws {
        guard referencePlayer.engine?.isRunning == true, let bufferFormat,
              bufferFormat.sampleRate == sampleRate, !samples.isEmpty,
              let buffer = Self.makeBuffer(samples: samples, format: bufferFormat) else {
            throw TunerError.engineFailed("The audio output changed. Try playing the reference again.")
        }
        try Task.checkCancellation()
        stopTone()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                playingID = id
                completion = continuation
                inputRecoveryUntil = .infinity
                onReferenceBoundary?(.infinity)
                referencePlayer.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack,
                                               completionHandler: Self.didPlay(self, id: id))
                referencePlayer.play()
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.finish(id: id, played: false) }
        }
        try Task.checkCancellation()
    }

    private func finish(id: UUID, played: Bool) {
        guard playingID == id else { return }
        playingID = nil
        let pending = completion
        completion = nil
        referencePlayer.stop()
        inputRecoveryUntil = CaptureClock.now + inputRecoverySeconds
        onReferenceBoundary?(inputRecoveryUntil)
        if played { pending?.resume() }
        else { pending?.resume(throwing: CancellationError()) }
    }

    func stopTone() {
        if let playingID { finish(id: playingID, played: false) }
    }

    func startMetronome(pattern: MetronomePattern, tempo: Double, accents: Bool, volume: Double) {
        guard player.engine != nil else { return }
        stopMetronome()
        clock = MetronomeClock(pattern: pattern, tempo: tempo)
        accentsEnabled = accents
        self.volume = volume
        player.volume = Float(volume)
        nextTickSampleTime = 0
        isMetronomeRunning = true
        if !player.isPlaying { player.play() }
        scheduleAhead()
        let scheduler = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleAhead()
            }
        }
        // Keep refilling while a slider, menu or scroll gesture tracks input.
        RunLoop.main.add(scheduler, forMode: .common)
        timer = scheduler
    }

    func updateMetronome(
        pattern: MetronomePattern? = nil,
        tempo: Double? = nil,
        accents: Bool? = nil,
        volume: Double? = nil
    ) {
        if let accents { accentsEnabled = accents }
        if let volume {
            self.volume = volume
            player.volume = Float(volume)
            if isMetronomeRunning { rescheduleMasks() }
        }
        guard isMetronomeRunning else {
            clock.update(pattern: pattern, tempo: tempo)
            return
        }
        if let pattern, pattern != clock.pattern {
            // A new time signature restarts the bar: keeping the tick index would put the
            // accents in the wrong places.
            startMetronome(
                pattern: pattern,
                tempo: tempo ?? clock.tempo,
                accents: accentsEnabled,
                volume: self.volume
            )
            return
        }
        clock.update(pattern: pattern, tempo: tempo)
    }

    func stopMetronome() {
        timer?.invalidate()
        timer = nil
        presentationTask?.cancel()
        presentationTask = nil
        pendingBeats.removeAll(keepingCapacity: true)
        if isMetronomeRunning && playingID == nil {
            inputRecoveryUntil = max(inputRecoveryUntil, CaptureClock.now + inputRecoverySeconds)
        }
        onClickReset?()
        isMetronomeRunning = false
        player.stop()
    }

    func stopAll() {
        stopTone()
        stopMetronome()
    }

    /// Rebuild unsounded click exclusions when the user mutes or unmutes.
    private func rescheduleMasks() {
        onClickReset?()
        for beat in pendingBeats {
            let accent = accentsEnabled && (beat.accent == .downbeat || beat.accent == .groupStart)
            if let buffer = accent ? accentClick : plainClick {
                scheduleMask(beat: beat, buffer: buffer)
            }
        }
    }

    private func scheduleMask(beat: MetronomeBeat, buffer: AVAudioPCMBuffer) {
        guard volume > 0, buffer.format.sampleRate > 0 else { return }
        let start = AVAudioTime.seconds(forHostTime: beat.hostTime) + player.outputPresentationLatency
        onClickScheduled?(start, Double(buffer.frameLength) / buffer.format.sampleRate)
    }

    /// Schedules every tick that falls inside the look-ahead window.
    private func scheduleAhead() {
        guard isMetronomeRunning, let accentClick, let plainClick else { return }
        guard let renderTime = player.lastRenderTime, renderTime.isHostTimeValid,
              let playerTime = player.playerTime(forNodeTime: renderTime),
              playerTime.sampleRate > 0 else { return }

        let sampleRate = playerTime.sampleRate
        let nowSample = Double(playerTime.sampleTime)
        let target = nowSample + 1.2 * sampleRate
        if nextTickSampleTime == 0 || nextTickSampleTime < nowSample {
            // On startup or after an underrun, schedule one future click. Never
            // enqueue a burst of missed clicks into the past.
            nextTickSampleTime = nowSample + 0.03 * sampleRate
        }

        var scheduled = 0
        while nextTickSampleTime < target, scheduled < 256 {
            scheduled += 1
            let accent = clock.accent
            let useAccent = accentsEnabled && (accent == .downbeat || accent == .groupStart)
            let buffer = useAccent ? accentClick : plainClick
            let sample = AVAudioFramePosition(nextTickSampleTime.rounded())
            let when = AVAudioTime(sampleTime: sample, atRate: sampleRate)
            player.scheduleBuffer(buffer, at: when, options: [], completionHandler: nil)

            let offset = max(0, (Double(sample) - nowSample) / sampleRate)
            pendingBeats.append(MetronomeBeat(
                tickIndex: clock.tickIndex,
                accent: accent,
                hostTime: renderTime.hostTime + AVAudioTime.hostTime(forSeconds: offset),
                duration: clock.tickDuration,
                beatNumber: clock.beatNumber,
                barNumber: clock.barNumber
            ))

            if let beat = pendingBeats.last { scheduleMask(beat: beat, buffer: buffer) }
            nextTickSampleTime += clock.tickDuration * sampleRate
            clock.advance()
        }
        presentScheduledBeats()
    }

    private func presentScheduledBeats() {
        guard presentationTask == nil, !pendingBeats.isEmpty else { return }
        presentationTask = Task { @MainActor [weak self] in
            while !Task.isCancelled, let beat = self?.pendingBeats.first {
                let delay = HostClock.seconds(from: HostClock.now, to: beat.hostTime)
                if delay > 0 {
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
                guard !Task.isCancelled, let self else { return }
                // The sleep uses a different clock. Confirm host time before forwarding.
                guard HostClock.now >= beat.hostTime else { continue }
                self.pendingBeats.removeFirst()
                self.onBeat?(beat)
            }
            if !Task.isCancelled { self?.presentationTask = nil }
        }
    }

    private static func makeBuffer(samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(samples.count)
              ),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for index in samples.indices {
            channel[index] = samples[index]
        }
        return buffer
    }
    #else
    func attach(to engine: AnyObject, sampleRate: Double) {}
    func playTone(_ samples: [Float]) {}
    func stopTone() {}
    func startMetronome(pattern: MetronomePattern, tempo: Double, accents: Bool, volume: Double) {}
    func updateMetronome(pattern: MetronomePattern? = nil, tempo: Double? = nil, accents: Bool? = nil, volume: Double? = nil) {}
    func stopMetronome() {}
    func stopAll() {}
    #endif
}
