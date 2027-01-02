import CSpeech
import Foundation
import KhutbaCore
import UIKit

/// The recognisers on the phone (Packages/LocalSpeech), one for each language.
/// The Arabic one takes about half a gigabyte of memory, so it is only there
/// while a khutbah is recorded. Two at once only where the second one is asked
/// for by name (`beside`): the Arabic one next to the Turkish one (SecondEar).
/// Everything runs on one queue of its own: the C code allows one call at a time.
final class LocalSpeech: @unchecked Sendable {
    static let shared = LocalSpeech()

    struct Heard: Sendable {
        let text: String
        let sure: Float
        let tokens: Int
        /// Seconds of work, without loading the model or waiting for it.
        let took: TimeInterval
        /// When each word was said. Only from the Turkish one.
        var words: [Recitation.Word] = []
    }

    private let queue = DispatchQueue(label: "khutba.speech", qos: .userInitiated)
    // Both used on the queue only.
    private var engines: [String: OpaquePointer] = [:]
    private var users = 0

    /// One core is enough, and the phone stays coolest that way.
    private static let threads: Int32 = 1

    /// A recording begins or ends. The last one that ends frees the memory.
    func begin() { queue.async { self.users += 1 } }
    func end() { queue.async { self.users -= 1; if self.users <= 0 { self.users = 0; self.free() } } }

    /// Loads now, so the first sentence does not wait for it.
    func prepare(_ speech: SpeechPackage) { queue.async { _ = self.load(speech) } }

    /// Memory is short, or the recogniser failed: the next piece loads it anew.
    func unload() { queue.async { self.free() } }
    /// Only this one goes; the other keeps writing.
    func unload(_ speech: SpeechPackage) { queue.async { self.free(speech.language) } }
    /// Loads it next to the one that is there. False: it does not work.
    func add(_ speech: SpeechPackage) async -> Bool {
        await withCheckedContinuation { cont in queue.async { cont.resume(returning: self.load(speech, beside: true)) } }
    }

    /// nil: it does not work. Takes seconds.
    func transcribe(_ samples: [Float], _ speech: SpeechPackage, beside: Bool = false) async -> Heard? {
        await withCheckedContinuation { cont in
            queue.async { cont.resume(returning: self.load(speech, beside: beside) ? self.run(samples, speech) : nil) }
        }
    }

    /// Seconds needed for this sound (without loading). nil: it does not work.
    func time(_ samples: [Float], _ speech: SpeechPackage) async -> TimeInterval? {
        await withCheckedContinuation { cont in
            queue.async {
                guard self.load(speech) else { cont.resume(returning: nil); return }
                let start = ProcessInfo.processInfo.systemUptime
                let worked = self.run(samples, speech) != nil
                cont.resume(returning: worked ? ProcessInfo.processInfo.systemUptime - start : nil)
            }
        }
    }

    // MARK: On the queue

    private func load(_ speech: SpeechPackage, beside: Bool = false) -> Bool {
        if engines[speech.language] != nil { return true }
        if !beside { free() }
        let files = speech.files.map { speech.folder.appendingPathComponent($0.name).path }
        var why = [CChar](repeating: 0, count: 128)
        let pointer = speech == .arabic ? ks_load(files[0], files[1], Self.threads, &why, Int32(why.count))
            : ks_small_load(files[0], files[1], Self.threads, &why, Int32(why.count))
        engines[speech.language] = pointer
        return pointer != nil
    }

    private func free() { for language in Array(engines.keys) { free(language) } }

    private func free(_ language: String) {
        guard let engine = engines.removeValue(forKey: language) else { return }
        if language == SpeechPackage.arabic.language { ks_free(engine) } else { ks_small_free(engine) }
    }

    private func run(_ samples: [Float], _ speech: SpeechPackage) -> Heard? {
        guard let engine = engines[speech.language] else { return nil }
        // Turkish only: the Arabic one writes quiet sound just as well.
        let samples = speech == .arabic ? samples : SoundLevel.raised(samples)
        var out = [CChar](repeating: 0, count: 8192)
        var sure: Float = 0
        var tokens: Int32 = 0
        let start = ProcessInfo.processInfo.systemUptime
        let transcribe = speech == .arabic ? ks_transcribe : ks_small_transcribe
        let result = transcribe(engine, samples, Int32(samples.count), speech.language, &out, Int32(out.count), &sure, &tokens)
        guard result == 0 else { return nil }
        let text = out.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        var heard = Heard(text: text.trimmingCharacters(in: .whitespacesAndNewlines), sure: sure, tokens: Int(tokens), took: ProcessInfo.processInfo.systemUptime - start)
        if speech != .arabic {
            var list: UnsafePointer<ks_word>?
            let count = Int(ks_small_words(engine, &list))
            if let list { heard.words = (0..<count).map { .init(start: Double(list[$0].start), end: Double(list[$0].end), upto: Int(list[$0].upto)) } }
        }
        return heard
    }
}

/// A language the phone writes itself, and the files for it, always exactly
/// this version. The sound of every other language goes to OpenAI.
struct SpeechPackage: Identifiable, Equatable, Sendable {
    struct File: Equatable, Sendable { let name: String; let bytes: Int64; let sha256: String }

    let language: String
    let version: String
    /// The address, without the version and the names of the files.
    private let source: String
    private let path: String
    /// In the order the recogniser wants them.
    let files: [File]
    private let folderName: String
    let limits: SpeechLimits

    var id: String { language }
    var megabytes: Int { Int((Double(files.reduce(0) { $0 + $1.bytes }) / 1_000_000).rounded()) }
    func url(_ f: File) -> URL? { URL(string: "https://huggingface.co/\(source)/resolve/\(version)/\(path)\(f.name)") }

    /// Cohere Transcribe 2.0 Nano: first the language part, then the sound part.
    static let arabic = SpeechPackage(
        language: "ar", version: "b136349f147af4160b079e667e00601eda37a4a8", source: "ggml-org/cohere-transcribe-2.0-nano-GGUF", path: "",
        files: [
            File(name: "cohere-transcribe-2.0-nano-Q8_0.gguf", bytes: 89_564_544,
                 sha256: "f74c2d3aad7fd4d21a35d4f073c52f773174f23f08e45714310defbc5ca711b7"),
            File(name: "mmproj-cohere-transcribe-2.0-nano-Q8_0.gguf", bytes: 383_457_888,
                 sha256: "8d63b09ac86cea21f190e35a3e7dabd0a1357499590fa9c7984c6e72c51ef90c"),
        ],
        folderName: "speech", limits: .arabic)

    /// TinyASR for Turkish: the recogniser, then what finds the pauses.
    static let turkish = SpeechPackage(
        language: "tr", version: "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239", source: "TelegramMessenger/TinyASR", path: "models/",
        files: [
            File(name: "tr-az.tzf.gz", bytes: 31_313_496,
                 sha256: "8c24de3262e4615cb0734a32be7ebf9e48eaddf60d9a9bfd4f95d16bb0691a78"),
            File(name: "silero_vad.onnx.gz", bytes: 1_936_861,
                 sha256: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13"),
        ],
        folderName: "speech-tr", limits: .turkish)

    static let all = [arabic, turkish]

    #if !STORE
    /// Hy-MT3-7B, translates Arabic into German (LocalModel). Not in `all`: nobody is asked for it.
    static let translation = SpeechPackage(
        language: "hy-mt3", version: "9426810141f5ab1052a4e623bb12f4f30879c83d", source: "mradermacher/Hy-MT3-7B-i1-GGUF", path: "",
        files: [File(name: "Hy-MT3-7B.i1-IQ4_XS.gguf", bytes: 4_167_996_000,
                     sha256: "217302865cf1af3aef334c039802a1a38e6e3311fb81d12c22797d2da6485912")],
        folderName: "translation", limits: .arabic)
    #endif

    static func of(_ language: String) -> SpeechPackage? { all.first { $0.language == language } }

    /// A folder of its own for each language, so that one can be deleted alone.
    var folder: URL {
        #if DEBUG
        // The test in the simulator brings the files along.
        if let dir = UserDefaults.standard.string(forKey: debugKey("localModelDir")), !dir.isEmpty {
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folderName, isDirectory: true)
    }

    /// Arabic was there first and keeps the names it had.
    func key(_ name: String) -> String { self == .arabic ? name : name + "." + language }
    /// Launch arguments of the build's tests: -speechState, -speechStateTr.
    func debugKey(_ name: String) -> String { self == .arabic ? name : name + language.capitalized }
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
        didSet {
            guard active, !oldValue, policy.way != .server else { return }
            LocalSpeech.shared.prepare(speech)
            if let secondEar { Task { await secondEar.start() } }   // after the one above
        }
    }
    /// The words of an unfinished piece so far, and of a finished one.
    var onEarly: ((String) -> Void)?
    /// For the test run: seconds of sound and of work.
    var onEarlyTook: ((Double, Double) -> Void)?
    /// For the test run: seconds of sound and of taking out the echo.
    var onCleaned: ((Double, Double) -> Void)?
    /// For the test run: why it did not listen early.
    var onNoEarly: ((String) -> Void)?
    var onWritten: ((String) -> Void)?
    /// Keeps every written piece, before it is sent.
    var journal: Journal?
    /// Nobody reads along right now (no internet): late text is better than none.
    var isPatient: () -> Bool = { false }
    /// Hears again, in Arabic, where the Turkish recogniser found no words.
    var secondEar: SecondEar?
    /// The server was told once why no verses are looked for (only the reason).
    private var toldWhy = false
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

    /// Fixed for this recording, whatever is chosen in Settings meanwhile.
    private let speech: SpeechPackage

    init(_ speech: SpeechPackage, maySendSound: Bool) {
        self.speech = speech
        watch = SoundWatch(speech.limits)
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
        #if !STORE
        SoundCleaning.shared.begin()
        #endif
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
            self.secondEar?.finish()
            LocalSpeech.shared.end()
            #if !STORE
            SoundCleaning.shared.free()
            #endif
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
        secondEar?.stop("memoryWarning")
        LocalSpeech.shared.unload()
        #if !STORE
        SoundCleaning.shared.stop("memory")
        #endif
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
            let heard = await LocalSpeech.shared.transcribe(sound, speech)
            hearsEarly = false
            guard let heard else { return }
            // The finished piece waits for this: a slow phone does without.
            // Twice in a row, because the very first time is often slower.
            slowEarly = heard.took > max(3, seconds * 0.4) ? slowEarly + 1 : 0
            if slowEarly > 1 { noEarly = true }
            onEarlyTook?(seconds, heard.took)
            guard piece == finished, endedAt == nil, heard.text.split(separator: " ").count > 1,
                  SpeechTrust.judge(text: heard.text, sure: heard.sure, tokens: heard.tokens, seconds: seconds, limits: speech.limits) == .good, !watch.hopeless else { return }
            onEarly?(heard.text)
        }
    }

    /// The next piece leaves the queue, with or without a text.
    private func done(_ parts: [TimedChunk]) {
        finished += 1
        guard !parts.isEmpty else { onEarly?(""); return }   // given up: nothing of it is sent
        for part in parts {
            var part = part
            journal?.add(part)
            onWritten?(part.said?.text ?? "")
            // Half an hour of sound would fill the memory while the texts wait.
            if part.said != nil, !maySendSound, !TestRun.enabled { part.forgetSound() }
            out.yield(part)
        }
    }

    private func check() {
        guard active else { return }
        let info = ProcessInfo.processInfo
        let hot = info.thermalState == .serious || info.thermalState == .critical
        if hot { secondEar?.stop("hot") }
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
    private var watch: SoundWatch
    /// When the sound of an unsure piece last did not get through: a connection
    /// too bad for sound still carries the texts.
    var soundFailed: Date?

    private func work() async {
        while let next = waiting.first {
            check()
            if next.chunk.handOver { waiting.removeFirst(); out.yield(next.chunk); continue }
            // Too hot and a call came: the backup phone takes over at once.
            if policy.way == .wait, waiting.contains(where: { $0.chunk.handOver }) { waiting.removeFirst(); done([]); continue }
            // Stopped: the phone may finish, but nobody waits long for it.
            let sinceEnd = endedAt.map { now - $0 } ?? 0
            if maySendSound {
                if policy.way == .server || sinceEnd > LocalSpeechPolicy.afterStop {
                    waiting.removeFirst(); done([next.chunk]); continue
                }
            } else {
                let patient = isPatient()
                if now - next.since > (patient ? LocalSpeechPolicy.dropAfterOffline : LocalSpeechPolicy.dropAfter) || sinceEnd > (patient ? 25 : 15) { waiting.removeFirst(); done([]); continue }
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

    /// Empty: given up. More than one: verses were recited in it.
    private func write(_ chunk: TimedChunk) async -> [TimedChunk] {
        let begun = now
        var sound = chunk.samples, tooSure: Float = 0
        #if !STORE   // first only on our own phones
        // The cleaned sound is only for the recogniser. Nobody waits for it.
        if waiting.count < 2, endedAt == nil {
            if let cleaned = await SoundCleaning.shared.cleaned(sound) {
                sound = cleaned
                if speech == .turkish { tooSure = SoundCleaning.tooSure }
            }
            onCleaned?(chunk.seconds, now - begun)
        }
        #endif
        var heard = await LocalSpeech.shared.transcribe(sound, speech)
        if heard == nil && !maySendSound {
            LocalSpeech.shared.unload()   // one fresh start
            heard = await LocalSpeech.shared.transcribe(sound, speech)
        }
        guard let heard else {
            LocalSpeech.shared.unload()
            giveUp()
            return maySendSound ? [chunk] : []
        }
        policy.engineWorked()
        tell()
        let trust = SpeechTrust.judge(text: heard.text, sure: heard.sure, tokens: heard.tokens, seconds: chunk.seconds, limits: speech.limits)
        watch.heard(sure: heard.sure - tooSure, words: heard.text.split(separator: " ").count, poor: trust == .poor)
        var done = chunk
        done.writeMs = Int((now - begun) * 1000)
        done.sure = heard.sure
        // Hardly a word is right: the server says so to everyone, and stops.
        if watch.hopeless, !maySendSound {
            done.said = .init(text: "", poor: true, unclear: true, stop: true)
            return [done]
        }
        // One unsure piece in clear sound: the server listens to just this one,
        // if it may. In unclear sound that would be piece after piece.
        if trust == .poor, maySendSound, !watch.unclear { done.unsure = true; return [done] }
        done.said = trust == .good ? .init(text: heard.text, poor: false, unclear: watch.unclear) : .init(text: "", poor: true, unclear: watch.unclear)
        if !toldWhy, speech == .turkish, let why = secondEar == nil ? "notLoaded" : secondEar?.why {
            toldWhy = true
            done.said?.noVerses = why
        }
        guard trust == .good, let ear = secondEar else { secondEar?.missed(); return [done] }
        // Turkish comes first: when it has to wait already, nothing is heard again.
        let parts = await ear.parts(of: chunk.samples, heard, behind: waiting.count > 1 || (endedAt != nil && !waiting.isEmpty))
        guard parts.contains(where: { !$0.verses.isEmpty }) else { return [done] }
        done.writeMs = Int((now - begun) * 1000)
        var from = 0
        return parts.enumerated().map { i, part in
            let to = part.to >= chunk.seconds ? chunk.samples.count : min(max(Int(part.to * 16_000), from), chunk.samples.count)
            var piece = TimedChunk(samples: Array(chunk.samples[from..<to]), at: chunk.at.addingTimeInterval(-Double(chunk.samples.count - to) / 16_000))
            piece.said = .init(text: part.text, poor: false, unclear: watch.unclear, verses: part.verses, noVerses: i == 0 ? done.said?.noVerses : nil)
            piece.writeMs = done.writeMs; piece.sure = done.sure
            from = to
            return piece
        }
    }
}
