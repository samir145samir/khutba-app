#if DEBUG
import AVFoundation
import Foundation

/// Automatic test in the simulator (backend/e2e/app-test.mjs): the app plays
/// a file instead of the microphone and "presses" its buttons by itself.
/// Everything after the microphone is the real app. Not part of the release.
///
///   -testAudio FILE   -testSpeed 4      play this file, 4x faster
///   -testStopAt S                       Stop button after S seconds of audio
///   -testCallAt S     -testCallFor S    a call: the microphone is taken away
///   -testCallLost YES                   ... and iOS never says that it ended
///   -testPauseAt S    -testPauseFor S   the Pause button, then "Go on"
///   -testRouteAt S                      AirPods: iOS stops the audio engine
@MainActor
enum AppTest {
    static let input: FileInput? = {
        let d = UserDefaults.standard
        guard let path = d.string(forKey: "testAudio") else { return nil }
        return try? FileInput(url: URL(fileURLWithPath: path), speed: max(d.double(forKey: "testSpeed"), 1))
    }()

    private static var started = false

    static func run(_ session: LiveSession) async {
        guard let input, !started else { return }
        started = true
        let d = UserDefaults.standard
        func wait(until seconds: Double) async {
            while input.position < seconds { try? await Task.sleep(nanoseconds: 20_000_000) }
        }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        await session.startRecording()

        func at(_ key: String, _ action: @escaping () async -> Void) {
            let s = d.double(forKey: key)
            guard s > 0 else { return }
            Task { await wait(until: s); await action() }
        }
        at("testStopAt") { session.stopRecording() }
        at("testCallAt") {
            input.blocked = true
            post(.began)
            await wait(until: d.double(forKey: "testCallAt") + d.double(forKey: "testCallFor"))
            input.blocked = false
            if !d.bool(forKey: "testCallLost") { post(.ended) }
        }
        at("testPauseAt") {
            session.pause()
            await wait(until: d.double(forKey: "testPauseAt") + d.double(forKey: "testPauseFor"))
            session.goOn()
        }
        at("testRouteAt") {
            input.stop()   // what iOS does to the engine before it tells the app
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: nil)
        }
    }

    private static func post(_ type: AVAudioSession.InterruptionType) {
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification,
                                        object: AVAudioSession.sharedInstance(),
                                        userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue])
    }
}

/// Plays a sound file like a microphone: time goes on while nobody listens,
/// so what is said during a call is gone, as in the mosque.
final class FileInput: @unchecked Sendable {
    let format: AVAudioFormat
    /// During the simulated call the microphone cannot be opened.
    var blocked = false
    private let file: AVAudioFile
    private let speed: Double
    private let queue = DispatchQueue(label: "khutba.testaudio")
    private var timer: DispatchSourceTimer?
    private var began: TimeInterval?
    private var next: AVAudioFramePosition = 0

    init(url: URL, speed: Double) throws {
        file = try AVAudioFile(forReading: url)
        format = file.processingFormat
        self.speed = speed
    }

    /// Seconds of audio since the recording began.
    var position: Double {
        queue.sync { began.map { (ProcessInfo.processInfo.systemUptime - $0) * speed } ?? 0 }
    }

    func start(_ deliver: @escaping (AVAudioPCMBuffer) -> Void) throws {
        if blocked { throw AudioCapture.InputError.unavailable }
        queue.sync {
            let now = ProcessInfo.processInfo.systemUptime
            if began == nil { began = now }
            next = AVAudioFramePosition((now - began!) * speed * format.sampleRate)
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: .milliseconds(20))
            t.setEventHandler { [weak self] in self?.play(deliver) }
            timer = t
            t.resume()
        }
    }

    func stop() { queue.sync { timer?.cancel(); timer = nil } }

    private func play(_ deliver: (AVAudioPCMBuffer) -> Void) {
        let due = AVAudioFramePosition((ProcessInfo.processInfo.systemUptime - began!) * speed * format.sampleRate)
        while next + 4096 <= due {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return }
            if next + 4096 <= file.length {
                file.framePosition = next
                guard (try? file.read(into: buffer, frameCount: 4096)) != nil else { return }
            } else {
                buffer.frameLength = 4096   // silence after the end of the file
                for c in 0..<Int(format.channelCount) {
                    buffer.floatChannelData![c].update(repeating: 0, count: 4096)
                }
            }
            next += 4096
            deliver(buffer)
        }
    }
}
#endif
