import AVFoundation
import UIKit

/// Records the microphone and delivers 16 kHz mono Float samples.
///
/// A khutbah must survive whatever happens to the phone meanwhile: after a
/// call, Siri, AirPods being put on, or a crash of the iOS audio service, the
/// recording starts again by itself. iOS does not always say when a call is
/// over, so a watchdog also notices when no sound arrives and tries again.
final class AudioCapture {

    var onSamples: (([Float]) -> Void)?
    /// The microphone was taken away (call, Siri, alarm).
    var onPause: (() -> Void)?
    /// Sound arrives again after `onPause`.
    var onResume: (() -> Void)?

    // Everything below is used on the main thread only, except `convert`,
    // which runs on the audio thread with its own converter.
    private var engine: AVAudioEngine?
    private var observers: [NSObjectProtocol] = []
    private var watchdog: Timer?
    private var running = false       // between start() and stop()
    private var paused = false        // onPause was reported, onResume not yet
    private let heard = LastHeard()

    /// No sound for this long although we record: start the input again.
    private static let silenceLimit: TimeInterval = 3

    private static let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000,
                                                 channels: 1, interleaved: false)!

    #if DEBUG
    /// Tests in the simulator play a file instead of the microphone.
    var testInput: FileInput?
    #endif

    static var isAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }

    static func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { cont.resume(returning: $0) }
        }
    }

    /// Sound really arrives (a restart that brings nothing does not count).
    var hears: Bool { heard.soundSecondsAgo < 20 }

    func start() throws {
        try startInput()
        heard.sound()
        running = true
        observe()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.check() }
    }

    func stop() {
        running = false
        watchdog?.invalidate()
        watchdog = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        stopInput()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Input

    private func startInput() throws {
        #if DEBUG
        if let testInput {
            try testInput.start(makeConverter(from: testInput.format))
            heard.now()
            return
        }
        #endif
        let session = AVAudioSession.sharedInstance()
        // .measurement turns off voice processing, which would treat a distant
        // speaker as background noise. Bluetooth is not allowed on purpose:
        // the microphone of AirPods hears the wearer, not the imam.
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
        // A ringing phone does not interrupt; only answering the call does.
        try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
        try session.setActive(true)
        if let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtIn)   // also with a wired headset
        }

        // Always a new engine: an old one can stay silent after a call.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw InputError.unavailable }
        let convert = makeConverter(from: format)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in convert(buffer) }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
        heard.now()
    }

    private func stopInput() {
        #if DEBUG
        testInput?.stop()
        #endif
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
    }

    private func restart() {
        guard running else { return }
        stopInput()
        do {
            try startInput()
            if paused { paused = false; onResume?() }
        } catch {
            heard.now()   // not possible yet (still in the call): the watchdog tries again
        }
    }

    // MARK: Interruptions

    private func observe() {
        func on(_ name: Notification.Name, _ handler: @escaping (Notification) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: handler))
        }
        on(AVAudioSession.interruptionNotification) { [weak self] note in
            guard let self, self.running,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began { self.pause() } else { self.restart() }
        }
        // Microphone or sample rate changed (AirPods, headset): iOS stops the engine.
        on(.AVAudioEngineConfigurationChange) { [weak self] note in
            guard let self, self.running, !self.paused else { return }
            if let changed = note.object as? AVAudioEngine, changed !== self.engine { return }
            self.restart()
        }
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in self?.restart() }
        on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            if self?.paused == true { self?.restart() }
        }
    }

    private func pause() {
        stopInput()
        heard.now()
        guard !paused else { return }
        paused = true
        onPause?()
    }

    private func check() {
        guard running, heard.secondsAgo > Self.silenceLimit else { return }
        restart()
    }

    // MARK: Conversion

    private func makeConverter(from format: AVAudioFormat) -> (AVAudioPCMBuffer) -> Void {
        let out = Self.outFormat
        let converter = AVAudioConverter(from: format, to: out)
        let deliver = onSamples
        let heard = heard
        return { buffer in
            heard.sound()
            guard let converter else { return }
            let ratio = out.sampleRate / buffer.format.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard let result = AVAudioPCMBuffer(pcmFormat: out, frameCapacity: capacity) else { return }
            var supplied = false
            var error: NSError?
            converter.convert(to: result, error: &error) { _, status in
                if supplied {
                    status.pointee = .noDataNow
                    return nil
                }
                supplied = true
                status.pointee = .haveData
                return buffer
            }
            guard error == nil, let ch = result.floatChannelData else { return }
            deliver?(Array(UnsafeBufferPointer(start: ch[0], count: Int(result.frameLength))))
        }
    }

    enum InputError: Error { case unavailable }
}

/// When the last sound arrived (set on the audio thread, read on the main thread).
private final class LastHeard: @unchecked Sendable {
    private let lock = NSLock()
    private var at = ProcessInfo.processInfo.systemUptime
    private var soundAt = ProcessInfo.processInfo.systemUptime
    func now() { lock.lock(); at = ProcessInfo.processInfo.systemUptime; lock.unlock() }
    func sound() { lock.lock(); at = ProcessInfo.processInfo.systemUptime; soundAt = at; lock.unlock() }
    var soundSecondsAgo: TimeInterval { lock.lock(); defer { lock.unlock() }; return ProcessInfo.processInfo.systemUptime - soundAt }
    var secondsAgo: TimeInterval { lock.lock(); defer { lock.unlock() }; return ProcessInfo.processInfo.systemUptime - at }
}
