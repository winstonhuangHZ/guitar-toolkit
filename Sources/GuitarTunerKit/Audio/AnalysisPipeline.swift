import Foundation

/// Owns the audio-analysis loop: it pulls the newest samples out of the ring buffer,
/// runs the detector on a private serial queue and hands finished readings to the UI.
///
/// Everything below runs off the main actor. One ordered delivery carries every
/// result from a given capture, even when the UI coalesces display updates.
final class AnalysisPipeline: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.guitartuner.analysis", qos: .userInitiated)
    private let ringBuffer: AudioSampleRingBuffer
    private let updateInterval: TimeInterval

    private var detector: PitchDetector
    private var pitchTracker = CalibratedPitchTracker()
    private var evaluator: TunerEvaluator
    private let spectrumAnalyzer = SpectrumAnalyzer()
    private let chromaAnalyzer = ChromaAnalyzer()
    private var selection: TuningSelection
    private var window: [Float] = []
    struct Frame: Sendable {
        let stamp: AudioCaptureStamp
        let startTime: TimeInterval
        let reading: TunerReading
        let spectrum: SpectrumSnapshot?
        let chroma: ChromaProfile?
        let analysedAt: TimeInterval
    }

    private var lastStamp: AudioCaptureStamp?
    private var expectedGeneration: UInt64
    private var cleanInputAfter: TimeInterval = -.infinity
    private var clicks = ClickExclusion()
    private var profile: AnalysisProfile
    private var frameIndex = 0
    private var showsSpectrum = true
    private var analyzesChroma = true

    #if canImport(AVFoundation)
    private var rawLevelProbe: InputLevelProbe?
    private var filteredLevelProbe: InputLevelProbe?

    func setLevelProbes(raw: InputLevelProbe?, filtered: InputLevelProbe?) {
        queue.async { [weak self] in
            self?.rawLevelProbe = raw
            self?.filteredLevelProbe = filtered
        }
    }
    #endif

    private var timer: DispatchSourceTimer?
    private var isRunning = false

    /// Set before starting the analyser. onReading also supports headless clients.
    var onReading: (@Sendable (TunerReading) -> Void)?
    var onFrame: (@Sendable (Frame) -> Void)?

    init(
        ringBuffer: AudioSampleRingBuffer,
        selection: TuningSelection,
        inputMode: AudioInputMode = .microphone,
        updateInterval: TimeInterval = PitchDetectionConfiguration.liveUpdateInterval
    ) {
        self.ringBuffer = ringBuffer
        self.selection = selection
        self.profile = AnalysisProfile.make(inputMode: inputMode, selection: selection)
        self.expectedGeneration = ringBuffer.currentGeneration
        self.updateInterval = max(0.02, updateInterval)
        self.detector = PitchDetector()
        self.evaluator = TunerEvaluator()
        configureLocked(selection: selection, profile: profile)
    }

    deinit {
        timer?.cancel()
    }

    // MARK: - Lifecycle

    func start() {
        let generation = ringBuffer.currentGeneration
        queue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.expectedGeneration = generation
            self.isRunning = true
            let interval = self.updateInterval
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(4))
            timer.setEventHandler { [weak self] in
                self?.tick()
            }
            self.timer = timer
            timer.resume()
            TunerLog.trace("analysis loop started (\(Int(1 / interval)) Hz)")
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.timer?.cancel()
            self.timer = nil
            self.isRunning = false
            self.resetLocked()
        }
    }

    // MARK: - Configuration

    func update(selection: TuningSelection, profile: AnalysisProfile) {
        let generation = ringBuffer.discardPriorSamples()
        queue.async { [weak self] in
            guard let self else { return }
            self.expectedGeneration = generation
            self.resetLocked()
            self.configureLocked(selection: selection, profile: profile)
        }
    }

    private func configureLocked(selection: TuningSelection, profile: AnalysisProfile) {
        self.selection = selection
        self.profile = profile
        chromaAnalyzer.configure(for: selection.preset, capoFret: selection.capoFret,
                                 referencePitch: selection.referencePitch)
        updateProfileLocked(profile)
    }

    /// Clearing the ring is immediate, so a queued delivery cannot count towards
    /// a different activity. Suppress the *entire* overlapping sample interval.
    func excludeInput(through deadline: TimeInterval) {
        let generation = ringBuffer.discardPriorSamples()
        queue.async { [weak self] in
            guard let self else { return }
            self.expectedGeneration = generation
            self.cleanInputAfter = deadline
            self.resetLocked()
        }
    }

    func scheduleClick(at start: TimeInterval, duration: TimeInterval) {
        queue.async { [weak self] in self?.clicks.schedule(at: start, duration: duration) }
    }

    func resetClickSchedule() {
        queue.async { [weak self] in self?.clicks.reset() }
    }

    func setWorkload(spectrum: Bool, chroma: Bool) {
        queue.async { [weak self] in
            self?.showsSpectrum = spectrum
            self?.analyzesChroma = chroma
        }
    }

    func setNoiseGateMultiplier(_ multiplier: Double) {
        queue.async { [weak self] in
            self?.pitchTracker.setNoiseMultiplier(multiplier)
        }
    }

    /// Keeps the spectrum display centred on the band that matters for this tuning.
    func updateSpectrumFrequencyRange(min: Double, max: Double) {
        queue.async { [weak self] in
            self?.spectrumAnalyzer.setFrequencyRange(min: min, max: max)
        }
    }

    func reset() {
        let generation = ringBuffer.currentGeneration
        queue.async { [weak self] in
            self?.expectedGeneration = generation
            self?.resetLocked()
        }
    }

    private func updateProfileLocked(_ profile: AnalysisProfile) {
        var configuration = detector.configuration
        configuration.minFrequency = profile.minFrequency
        configuration.maxFrequency = profile.maxFrequency
        detector.configuration = configuration
    }

    private func resetLocked() {
        pitchTracker.reset()
        evaluator.reset()
        lastStamp = nil
        frameIndex = 0
    }

    // MARK: - Loop

    private func tick() {
        guard isRunning else { return }
        let sampleRate = ringBuffer.sampleRate
        guard sampleRate.isFinite, sampleRate > 0 else { return }
        updateAnalysisWindow(sampleRate: sampleRate)
        // Analyse all windows from the same chronological snapshot. Each analyser
        // uses the suffix that fits its own window. Never sample the ring twice.
        let requested = max(detector.configuration.analysisWindowSize,
                            showsSpectrum ? spectrumAnalyzer.windowSize : 0,
                            analyzesChroma ? chromaAnalyzer.maximumWindowSize : 0)
        guard let stamp = ringBuffer.snapshot(count: requested, after: lastStamp, into: &window),
              stamp.generation == expectedGeneration, stamp.sampleRate == sampleRate else { return }
        let count = window.count
        let now = stamp.endTime
        let start = now - Double(count) / sampleRate
        if let previous = lastStamp, now - previous.endTime > 0.2 || previous.droppedBlocks != stamp.droppedBlocks {
            resetLocked()
        }
        lastStamp = stamp
        guard count >= detector.configuration.minimumSampleCount, start > cleanInputAfter else { return }
        clicks.suppress(in: &window, rate: sampleRate, endingAt: now)
        let frame = window
        let stabilized = pitchTracker.process(frame, sampleRate: sampleRate, time: now, detector: &detector)
        let analysis = stabilized.analysis

        frameIndex += 1
        if frameIndex == 1 || frameIndex % 100 == 0 {
            TunerLog.trace(
                "frame \(frameIndex): \(count) samples, rms \(String(format: "%.4f", analysis.rms))"
                    + ", clarity \(String(format: "%.2f", analysis.clarity))"
                    + ", pitch \(analysis.frequency.map { String(format: "%.1f Hz", $0) } ?? "—")"
            )
        }

        let reading = evaluator.evaluate(stabilized, selection: selection, timestamp: now)
        #if canImport(AVFoundation)
        if let rawLevelProbe, let filteredLevelProbe, frameIndex.isMultiple(of: 4) {
            let stringID: Int?
            if case let .string(string) = reading.target?.kind { stringID = string.id }
            else { stringID = nil }
            TunerLog.trace("input levels t=\(now) raw=\(rawLevelProbe.drain()) eq=\(filteredLevelProbe.drain()) "
                + "ringRMS=\(analysis.rms) ringPeak=\(frame.reduce(Float.zero) { max($0, abs($1)) }) samples=\(count) "
                + "floor=\(pitchTracker.noiseFloor.floor / pitchTracker.inputGain) gain=\(pitchTracker.inputGain) gate=\(analysis.gate) rawHz=\(analysis.frequency ?? 0) "
                + "stableHz=\(reading.frequency ?? 0) targetMIDI=\(reading.target?.note.midiNumber ?? -1) "
                + "stringID=\(stringID ?? -1) cents=\(reading.cents ?? .nan) held=\(reading.isHeld)")
        }
        #endif


        let spectrum = showsSpectrum && frameIndex.isMultiple(of: 4)
            ? spectrumAnalyzer.analyze(samples: frame, sampleRate: sampleRate) : nil
        let chroma = analyzesChroma && !frameIndex.isMultiple(of: 2) && count >= 1024
            ? chromaAnalyzer.analyze(samples: frame, sampleRate: sampleRate) : nil
        guard stamp.generation == ringBuffer.currentGeneration else { return }
        onReading?(reading)
        onFrame?(Frame(stamp: stamp, startTime: start, reading: reading, spectrum: spectrum,
                       chroma: chroma, analysedAt: CaptureClock.now))
    }

    /// Low tunings need a longer window to see enough periods: 8-string F♯1 (23 Hz) has a
    /// 43 ms period, so four periods already need ~170 ms — twice the default 4096-sample
    /// window at 48 kHz. The window grows with the tuning and stays where it is otherwise.
    private func updateAnalysisWindow(sampleRate: Double) {
        let target = detector.configuration.liveWindowSize(sampleRate: sampleRate)
        if detector.configuration.analysisWindowSize != target {
            detector.configuration.analysisWindowSize = target
        }
    }
}
