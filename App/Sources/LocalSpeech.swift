import CSpeech
import Foundation
import KhutbaCore
import UIKit

/// The recogniser on the phone (Packages/LocalSpeech). It takes about half a
/// gigabyte of memory, so it is only there while a khutbah is recorded.
/// Everything runs on one queue of its own: the C code allows one call at a time.
final class LocalSpeech: @unchecked Sendable {
    static let shared = LocalSpeech()

    struct Heard: Sendable {
        let text: String
        let sure: Float
        let tokens: Int
        /// Seconds of work, without loading the model or waiting for it.
        let took: TimeInterval
    }

    private let queue = DispatchQueue(label: "khutba.speech", qos: .userInitiated)
    // Both used on the queue only.
    private var engine: OpaquePointer?
    private var users = 0

    /// One core is enough, and the phone stays coolest that way.
    private static let threads: Int32 = 1

    /// A recording begins or ends. The last one that ends frees the memory.
    func begin() { queue.async { self.users += 1 } }
    func end() { queue.async { self.users -= 1; if self.users <= 0 { self.users = 0; self.free() } } }

    /// Loads now, so the first sentence does not wait for it.
    func prepare() { queue.async { _ = self.load() } }

    /// Memory is short, or the recogniser failed: the next piece loads it anew.
    func unload() { queue.async { self.free() } }

    /// nil: it does not work. Takes seconds.
    func transcribe(_ samples: [Float]) async -> Heard? {
        await withCheckedContinuation { cont in
            queue.async { cont.resume(returning: self.load() ? self.run(samples) : nil) }
        }
    }

    /// Seconds needed for this sound (without loading). nil: it does not work.
    func time(_ samples: [Float]) async -> TimeInterval? {
        await withCheckedContinuation { cont in
            queue.async {
                guard self.load() else { cont.resume(returning: nil); return }
                let start = ProcessInfo.processInfo.systemUptime
                let worked = self.run(samples) != nil
                cont.resume(returning: worked ? ProcessInfo.processInfo.systemUptime - start : nil)
            }
        }
    }

    // MARK: On the queue

    private func load() -> Bool {
        if engine != nil { return true }
        let files = SpeechFiles.all.map { SpeechFiles.folder.appendingPathComponent($0.name).path }
        var why = [CChar](repeating: 0, count: 128)
        engine = ks_load(files[0], files[1], Self.threads, &why, Int32(why.count))
        return engine != nil
    }

    private func free() {
        if let engine { ks_free(engine) }
        engine = nil
    }

    private func run(_ samples: [Float]) -> Heard? {
        guard let engine else { return nil }
        var out = [CChar](repeating: 0, count: 8192)
        var sure: Float = 0
        var tokens: Int32 = 0
        let start = ProcessInfo.processInfo.systemUptime
        let result = ks_transcribe(engine, samples, Int32(samples.count), "ar", &out, Int32(out.count), &sure, &tokens)
        guard result == 0 else { return nil }
        let text = out.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        return Heard(text: text.trimmingCharacters(in: .whitespacesAndNewlines), sure: sure, tokens: Int(tokens), took: ProcessInfo.processInfo.systemUptime - start)
    }
}

/// The two files of the speech model, always exactly this version.
enum SpeechFiles {
    struct File: Sendable { let name: String; let bytes: Int64; let sha256: String }

    static let version = "b136349f147af4160b079e667e00601eda37a4a8"
    static let base = "https://huggingface.co/ggml-org/cohere-transcribe-2.0-nano-GGUF/resolve/\(version)/"
    /// First the language part, then the sound part (the order ks_load wants).
    static let all = [
        File(name: "cohere-transcribe-2.0-nano-Q8_0.gguf", bytes: 89_564_544,
             sha256: "f74c2d3aad7fd4d21a35d4f073c52f773174f23f08e45714310defbc5ca711b7"),
        File(name: "mmproj-cohere-transcribe-2.0-nano-Q8_0.gguf", bytes: 383_457_888,
             sha256: "8d63b09ac86cea21f190e35a3e7dabd0a1357499590fa9c7984c6e72c51ef90c"),
    ]

    static let folder: URL = {
        #if DEBUG
        // The test in the simulator brings the files along.
        if let dir = UserDefaults.standard.string(forKey: "localModelDir"), !dir.isEmpty {
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("speech", isDirectory: true)
    }()
}

/// Turns the pieces of one recording into text on the phone, in their order,
/// and passes them on. While the phone cannot keep up, pieces pass as sound
/// (LocalSpeechPolicy). Recognising and sending are two steps: without
/// internet the phone keeps writing, and only the short texts wait.
@MainActor
final class PhoneWriter {
    /// The same pieces: with a text, or unchanged for the server to hear.
    let pieces: AsyncStream<TimedChunk>
    /// This phone records for everyone. A backup phone writes nothing and
    /// needs no recogniser in its memory.
    var active = false {
        didSet { if active && !oldValue && policy.way != .server { LocalSpeech.shared.prepare() } }
    }
    /// The words of an unfinished piece so far, and of a finished one.
    var onEarly: ((String) -> Void)?
    /// For the test run: seconds of sound and of work.
    var onEarlyTook: ((Double, Double) -> Void)?
    /// For the test run: why it did not listen early.
    var onNoEarly: ((String) -> Void)?
    var onWritten: ((String) -> Void)?
    /// Pieces that are done with; tells which piece early words belong to.
    private var finished = 0
    private var hearsEarly = false
    /// This phone is too slow or short of memory for it.
    private var noEarly = false
    private var slowEarly = 0
    /// The phone cannot keep up any more, or can again (nil).
    var onTrouble: ((LocalSpeechPolicy.Trouble?) -> Void)?

    private let out: AsyncStream<TimedChunk>.Continuation
    private var policy: LocalSpeechPolicy
    private var waiting: [(chunk: TimedChunk, since: TimeInterval)] = []
    /// When the piece being written now came in.
    private var writingSince: TimeInterval?
    private var endedAt: TimeInterval?
    private var told: LocalSpeechPolicy.Trouble?

    init(maySendSound: Bool) {
        policy = LocalSpeechPolicy(maySendSound: maySendSound)
        (pieces, out) = AsyncStream<TimedChunk>.makeStream(bufferingPolicy: .unbounded)
    }

    var maySendSound: Bool { policy.maySendSound }
    /// Pieces are still without a text.
    var isBusy: Bool { writingSince != nil || !waiting.isEmpty }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Runs until the recording has ended and its last piece is passed on.
    func run(_ sound: AsyncStream<TimedChunk>) {
        LocalSpeech.shared.begin()
        // Rings when a piece comes in and every two seconds (heat, waiting time).
        let (bell, ring) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        Task {
            for await chunk in sound { self.waiting.append((chunk, self.now)); ring.yield() }
            self.endedAt = self.now
            ring.yield()
        }
        let clock = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                self.check()
                ring.yield()
            }
        }
        Task {
            for await _ in bell {
                await self.work()
                if self.endedAt != nil && self.waiting.isEmpty { break }
            }
            clock.cancel()
            self.out.finish()
            LocalSpeech.shared.end()
        }
    }

    /// Something keeps the phone from writing: from now on as after an error
    /// (the server does not know texts yet, the app died while writing).
    func giveUp() {
        policy.engineFailed()
        tell()
    }

    /// iOS closes apps that keep too much now. If the server may help, it does.
    func lowMemory() {
        noEarly = true
        LocalSpeech.shared.unload()
        if maySendSound { giveUp() }
    }

    /// Listens to a piece that still goes on, only to show its words early.
    /// Never when that could delay anything, or nobody looks at the screen.
    func early(_ sound: [Float], piece: Int) {
        let info = ProcessInfo.processInfo
        let no: String? = !active ? "notRecording" : noEarly ? "slowOrMemory" : hearsEarly ? "stillListening" : isBusy ? "writing"
            : endedAt != nil ? "ended" : piece != finished ? "piece" : policy.trouble != nil ? "trouble"
            : info.isLowPowerModeEnabled ? "lowPower" : ![.nominal, .fair].contains(info.thermalState) ? "hot"
            : UIApplication.shared.applicationState != .active ? "notOnScreen" : nil
        if let no { onNoEarly?(no); return }
        hearsEarly = true
        Task {
            let seconds = Double(sound.count) / 16_000
            let heard = await LocalSpeech.shared.transcribe(sound)
            hearsEarly = false
            guard let heard else { return }
            // The finished piece waits for this: a slow phone does without.
            // Twice in a row, because the very first time is often slower.
            slowEarly = heard.took > max(3, seconds * 0.4) ? slowEarly + 1 : 0
            if slowEarly > 1 { noEarly = true }
            onEarlyTook?(seconds, heard.took)
            guard piece == finished, endedAt == nil, heard.text.split(separator: " ").count > 1,
                  SpeechTrust.judge(text: heard.text, sure: heard.sure, tokens: heard.tokens, seconds: seconds) == .good else { return }
            onEarly?(heard.text)
        }
    }

    /// The next piece leaves the queue, with or without a text.
    private func done(_ piece: TimedChunk?) {
        finished += 1
        guard let piece else { onEarly?(""); return }   // given up: nothing of it is sent
        onWritten?(piece.said?.text ?? "")
        out.yield(piece)
    }

    private func check() {
        guard active else { return }
        let info = ProcessInfo.processInfo
        let hot = info.thermalState == .serious || info.thermalState == .critical
        let oldest = writingSince ?? waiting.first?.since
        policy.update(hot: hot, lowPower: info.isLowPowerModeEnabled, behind: oldest.map { now - $0 } ?? 0, now: now)
        tell()
    }

    private func tell() {
        guard told != policy.trouble else { return }
        told = policy.trouble
        onTrouble?(told)
    }

    /// Only a warning: bad sound never sends anything to the server.
    private var watch = SoundWatch()
    /// When the sound of an unsure piece last did not get through: a connection
    /// too bad for sound still carries the texts.
    var soundFailed: Date?

    private func work() async {
        while let next = waiting.first {
            check()
            if next.chunk.handOver { waiting.removeFirst(); out.yield(next.chunk); continue }
            // Too hot and a call came: the backup phone takes over at once.
            if policy.way == .wait, waiting.contains(where: { $0.chunk.handOver }) { waiting.removeFirst(); done(nil); continue }
            // Stopped: the phone may finish, but nobody waits long for it.
            let sinceEnd = endedAt.map { now - $0 } ?? 0
            if maySendSound {
                if policy.way == .server || sinceEnd > LocalSpeechPolicy.afterStop {
                    waiting.removeFirst(); done(next.chunk); continue
                }
            } else {
                if now - next.since > LocalSpeechPolicy.dropAfter || sinceEnd > 15 { waiting.removeFirst(); done(nil); continue }
                if policy.way == .wait && endedAt == nil { return }   // the bell rings again
            }
            waiting.removeFirst()
            writingSince = next.since
            let begun = now
            let written = await write(next.chunk)
            writingSince = nil
            done(written)
            // iOS closes an app in the background that uses 48 s of processor
            // time within 60 s.
            let rest = now + (now - begun) * 0.6
            while endedAt == nil, now < rest, UIApplication.shared.applicationState != .active {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            check()
        }
    }

    private func write(_ chunk: TimedChunk) async -> TimedChunk? {
        let begun = now
        var heard = await LocalSpeech.shared.transcribe(chunk.samples)
        if heard == nil && !maySendSound {
            LocalSpeech.shared.unload()   // one fresh start
            heard = await LocalSpeech.shared.transcribe(chunk.samples)
        }
        guard let heard else {
            LocalSpeech.shared.unload()
            giveUp()
            return maySendSound ? chunk : nil
        }
        policy.engineWorked()
        tell()
        let trust = SpeechTrust.judge(text: heard.text, sure: heard.sure, tokens: heard.tokens, seconds: chunk.seconds)
        watch.heard(sure: heard.sure, words: heard.text.split(separator: " ").count, poor: trust == .poor)
        var done = chunk
        done.writeMs = Int((now - begun) * 1000)
        done.sure = heard.sure
        // One unsure piece in clear sound: the server listens to just this one,
        // if it may. In unclear sound that would be piece after piece.
        if trust == .poor, maySendSound, !watch.unclear { done.unsure = true; return done }
        done.said = trust == .good ? .init(text: heard.text, poor: false, unclear: watch.unclear) : .init(text: "", poor: true, unclear: watch.unclear)
        return done
    }
}
