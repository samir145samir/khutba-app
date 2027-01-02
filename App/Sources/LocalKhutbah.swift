#if !STORE
import AVFoundation
import Combine
import CSpeech
import KhutbaCore
import os
import SwiftUI
import UIKit

// Only in builds for our own phones (LocalMode): the whole khutbah on the phone, Arabic to
// German. Microphone, recogniser and Hy-MT3-7B, without any server. The sound is
// kept on the iPhone if wanted (LocalSound), nothing leaves it by itself.

/// Hy-MT3-7B on the graphics chip. iOS allows that only while the app is open.
final class LocalTranslator: @unchecked Sendable {
    static let shared = LocalTranslator()
    static var file: URL { SpeechPackage.translation.whole(SpeechPackage.translation.files[0]) }
    static var isThere: Bool { SpeechModel.size(file) == SpeechPackage.translation.files[0].bytes }

    struct Done: Sendable {
        let text: String
        let promptTokens, tokens: Int
        let promptSeconds, seconds: Double
        /// It stopped at the limit, the end is missing.
        let cut: Bool
    }

    private let queue = DispatchQueue(label: "khutba.translate", qos: .userInitiated)
    private var engine: OpaquePointer?

    /// nil: it works. Else what did not.
    func load() async -> String? {
        await withCheckedContinuation { cont in queue.async { cont.resume(returning: self.open()) } }
    }
    func unload() { queue.async { self.close() } }

    /// Passes on what is written so far, about three times a second.
    private final class Listener {
        let tell: @Sendable (String) -> Void
        var last = 0.0
        init(_ tell: @escaping @Sendable (String) -> Void) { self.tell = tell }
        func got(_ text: UnsafePointer<CChar>) {
            let now = ProcessInfo.processInfo.systemUptime
            // nil: it ends in the middle of a letter. The next word brings the rest.
            guard now - last > 0.35, let words = String(validatingUTF8: text) else { return }
            last = now
            tell(words)
        }
    }

    private static let pass: @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Void = { text, who in
        guard let text, let who else { return }
        Unmanaged<Listener>.fromOpaque(who).takeUnretainedValue().got(text)
    }

    func translate(_ request: String, soFar: (@Sendable (String) -> Void)? = nil) async -> Done? {
        await withCheckedContinuation { cont in
            queue.async {
                guard self.open() == nil, let engine = self.engine else { cont.resume(returning: nil); return }
                var out = [CChar](repeating: 0, count: 8192)
                var times = kt_times()
                let listener = soFar.map(Listener.init)
                let result = withExtendedLifetime(listener) {
                    kt_translate(engine, request, 400, &out, Int32(out.count), &times,
                                 listener == nil ? nil : Self.pass,
                                 listener.map { Unmanaged.passUnretained($0).toOpaque() })
                }
                guard result == 0 else { self.close(); cont.resume(returning: nil); return }   // the next one loads it anew
                cont.resume(returning: Done(text: String(cString: out), promptTokens: Int(times.prompt_tokens), tokens: Int(times.tokens),
                                            promptSeconds: times.prompt_seconds, seconds: times.seconds, cut: times.cut != 0))
            }
        }
    }

    private func open() -> String? {
        if engine != nil { return nil }
        var why = [CChar](repeating: 0, count: 128)
        engine = kt_load(Self.file.path, 99, 2, &why, Int32(why.count))
        return engine == nil ? String(cString: why) : nil
    }
    private func close() { kt_free(engine); engine = nil }
}

/// One khutbah as it is saved and shared.
struct LocalRecord: Codable {
    struct Line: Codable, Identifiable {
        var id: Int
        /// Seconds since the start: where the words begin and end.
        var from, to: Double
        var arabic: [String]
        var german = ""
        var verses: [String] = []
        /// Seconds from the end of the words until the text was there.
        var arabicAfter = 0.0, germanAfter = 0.0
        /// Seconds of work.
        var hearing = 0.0, reading = 0.0, writing = 0.0
        var readTokens = 0, writtenTokens = 0
        var usedMB = 0, freeMB = 0, heat = 0
        var battery: Float = 0
        var failed = false
        /// Seconds from the end of the words until the first German words were there.
        var firstAfter: Double?
        /// The same text in its parts, for the screen: words or verses.
        var parts: [Part]?
    }
    struct Part: Codable {
        var arabic = "", german = ""
        var verses: [String] = []
        /// Only a part of the verses was said, the card shows all of them.
        var partly: Bool?
        /// A known sentence with its fixed translation, not by the model.
        var fixed: Bool?
        /// A known hadith (HadithCutter), and which characters of its German text were said.
        var hadith: Int?
        var said: [[Int]]?
    }
    struct Piece: Codable { var from, to: Double; var text: String; var sure: Float; var took: Double; var poor: Bool }

    var begun = Date()
    var phone = "", system = ""
    var model = "Cohere Nano Q8 + Hy-MT3-7B IQ4_XS"
    var pieces: [Piece] = []
    var lines: [Line] = []
    var events: [String] = []

    var name: String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd-HHmmss"
        return "khutbah-" + format.string(from: begun)
    }

    /// Heard, but not translated (yet).
    var rest: [Piece] {
        let done = lines.last?.to ?? -1
        return pieces.filter { $0.to > done && ($0.poor || !$0.text.isEmpty) }
    }

    var readable: String {
        let open = rest.filter { !$0.poor }.map(\.text)
        return translated + (open.isEmpty ? "" : "\n\n(noch nicht übersetzt)\n" + open.joined(separator: " "))
    }

    private var translated: String {
        lines.map { l in
            String(format: "[%d:%02d] nach %.0f s\n", Int(l.from) / 60, Int(l.from) % 60, l.germanAfter) + l.german + "\n" + l.arabic.joined(separator: " ")
        }.joined(separator: "\n\n")
    }
}

/// The German that is being written. On its own, so that only its card is drawn anew.
@MainActor
final class LocalWriting: ObservableObject {
    static let shared = LocalWriting()
    static var wanted: Bool { UserDefaults.standard.object(forKey: "localWords") as? Bool ?? true }
    @Published fileprivate(set) var parts: [LocalRecord.Part] = []
}

@MainActor
final class LocalKhutbah: ObservableObject {
    static let shared = LocalKhutbah()
    enum State: Equatable { case idle, loading, running, ending, failed(String) }
    /// It needs the microphone, the models and its page.
    var isBusy: Bool { state == .loading || state == .running || state == .ending }
    static let noMicrophone = "Das Mikrofon ist nicht erlaubt."

    @Published private(set) var state = State.idle
    @Published private(set) var record = LocalRecord()
    @Published private(set) var saved: [URL] = []
    @Published private(set) var waiting = 0
    @Published private(set) var micPaused = false
    /// By the person, for a break or words nobody needs (PauseGate).
    @Published private(set) var paused = false {
        didSet {
            guard paused != oldValue else { return }
            gate.isShut = paused
            event(paused ? "Pause" : "Weiter")
            if paused { Notices.shared.remindOfPause(in: PauseGate.reminder) } else { Notices.shared.withdraw(.paused) }
        }
    }
    private let gate = PauseGate()
    /// The last thing that was said could not be understood.
    @Published private(set) var unclear = false
    /// Its German is being written: where these words end (seconds). See LocalWriting.
    @Published private(set) var writing: Double?

    static let folder = URL.documentsDirectory.appendingPathComponent("Khutbahs", isDirectory: true)

    private struct Sound: Sendable { let samples: [Float]; let from, to: Double }
    private struct Said { let text: String; let from, to: Double; let arabicAfter, took: Double }
    private struct Unit { var said: [Said]; let before: [String] }

    private var capture: AudioCapture?
    private var tape: LocalSound?
    /// The sound of this khutbah is being kept.
    @Published private(set) var keepsSound = false
    /// A recording is being made small: it cannot be shared for a moment.
    @Published private(set) var packing = false
    private var packed = Set<String>()
    private var ears: Ears?
    private var begunAt: TimeInterval = 0
    private var open: [Said] = []
    private var past: [String] = []
    private var cutter = VerseCutter(quran: .shared)
    private var units: AsyncStream<Unit>.Continuation?
    private var work: Task<Void, Never>?
    private var hearing: Task<Void, Never>?
    /// Nobody goes on speaking: then what is open is translated.
    private var pause: Task<Void, Never>?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        list()
        pack()   // the app was closed in the middle of the last one
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.event("Speicherwarnung") }
        }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.event("Wärme \(ProcessInfo.processInfo.thermalState.rawValue)") }
        }
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime - begunAt }
    static var free: Int { os_proc_available_memory() / 1_000_000 }

    // MARK: Start and stop

    /// Both models into the memory. nil: ready.
    func load() async -> String? {
        guard LocalTranslator.isThere else { return "Das Übersetzungsmodell fehlt auf dem iPhone." }
        LocalSpeech.shared.begin()
        LocalSpeech.shared.prepare(.arabic)
        guard await LocalSpeech.shared.transcribe([Float](repeating: 0, count: 16_000), .arabic) != nil else {
            LocalSpeech.shared.end()
            return "Das Hörmodell lädt nicht."
        }
        if let why = await LocalTranslator.shared.load() {
            LocalSpeech.shared.end()
            return "Das Übersetzungsmodell lädt nicht (\(why))."
        }
        // The first one is slower: not in the khutbah.
        guard await LocalTranslator.shared.translate(PhonePrompt.german("الحمد لله رب العالمين", before: [])) != nil else {
            LocalSpeech.shared.end()
            return "Das Übersetzungsmodell rechnet nicht."
        }
        return nil
    }

    /// `file`: a sound file at its own speed instead of the microphone.
    func start(file: URL? = nil) async {
        guard state != .loading, state != .running, state != .ending else { return }
        state = .loading
        LocalPlayer.shared.close()
        UIApplication.shared.isIdleTimerDisabled = true
        if file == nil {
            guard await AudioCapture.requestPermission() else { return fail(Self.noMicrophone) }
        }

        record = LocalRecord()
        record.phone = Self.machine; record.system = UIDevice.current.systemVersion
        open = []; past = []; waiting = 0; firstWords = nil; micPaused = false; paused = false; unclear = false
        cutter = VerseCutter(quran: .shared)
        begunAt = ProcessInfo.processInfo.systemUptime
        event("Start, Akku \(Int(UIDevice.current.batteryLevel * 100)) %, belegt \(SecondEar.used) MB, frei \(Self.free) MB")

        let (pieces, sound) = AsyncStream<Sound>.makeStream(bufferingPolicy: .unbounded)
        let (list, units) = AsyncStream<Unit>.makeStream(bufferingPolicy: .unbounded)
        self.units = units
        let ears = Ears { sound.yield(Sound(samples: $0, from: $1, to: $2)) } ended: { sound.finish() }
        self.ears = ears
        // The microphone first: what is said while the models load waits in `pieces`.
        if file == nil {
            let capture = AudioCapture()
            if LocalSound.wanted {
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                tape = LocalSound(Self.folder.appendingPathComponent(record.name + ".wav")) { [weak self] in
                    Task { @MainActor in self?.keepsSound = false; self?.event("Ton wird nicht mehr gespeichert") }
                }
                keepsSound = tape != nil
                if tape == nil { event("Ton wird nicht gespeichert, kein Platz") }
            }
            let keeps = self.tape
            let gate = gate
            capture.onSamples = { guard !gate.isShut else { return }; ears.add($0); keeps?.add($0) }
            capture.onPause = { [weak self] in Task { @MainActor in self?.micPaused = true; self?.event("Mikrofon weg") } }
            capture.onResume = { [weak self] in Task { @MainActor in self?.micPaused = false; self?.event("Mikrofon wieder da") } }
            do { try capture.start() } catch { return fail("Das Mikrofon startet nicht.") }
            self.capture = capture
            save()   // the text belongs to the sound from the start
        }
        if let why = await load() { return fail(why) }
        event("Modelle geladen")
        hearing = Task {
            for await piece in pieces { await self.hear(piece) }
            self.close()
            self.units?.finish()
        }
        work = Task {
            for await unit in list { await self.translate(unit) }
        }
        if let file, !ears.play(file) { return fail("Die Tondatei lässt sich nicht lesen.") }
        state = .running
        save()
    }

    /// Everything said so far is still translated.
    func stop() async {
        guard state == .running else { return }
        paused = false
        state = .ending
        event("Stopp")
        capture?.stop(); capture = nil
        ears?.finish(); ears = nil
        await tape?.finish()
        tape = nil; keepsSound = false
        await hearing?.value
        await work?.value
        event("Fertig, Akku \(Int(UIDevice.current.batteryLevel * 100)) %")
        save()
        release()
        state = .idle
        list()
        pack()
    }

    /// What was said so far is still translated; then nothing is heard, translated
    /// or kept until it goes on. The kept sound has silence there (LocalSound).
    func hold() {
        guard state == .running, !paused, capture != nil else { return }
        paused = true
        unclear = false
        ears?.pause()
        save()
    }

    func goOn() {
        guard paused else { return }
        paused = false
        unclear = false
        save()
    }

    /// Waits until a file has been played to its end.
    func played() async { await ears?.played() }

    private func fail(_ why: String) {
        capture?.stop(); capture = nil
        ears?.finish(); ears = nil
        release()
        event(why)
        state = .failed(why)
        guard let tape else { return }
        // The sound is there, even if nothing could be translated.
        self.tape = nil; keepsSound = false
        save()
        Task { await tape.finish(); self.list(); self.pack() }
    }

    private func release() {
        writing = nil; LocalWriting.shared.parts = []
        pause?.cancel(); pause = nil
        UIApplication.shared.isIdleTimerDisabled = false
        LocalSpeech.shared.end()
        LocalTranslator.shared.unload()
    }

    // MARK: The work

    private func hear(_ sound: Sound) async {
        let seconds = sound.to - sound.from
        var result = await LocalSpeech.shared.transcribe(sound.samples, .arabic)
        if result == nil {
            event("Hören ging nicht, neuer Versuch")
            LocalSpeech.shared.unload()   // one fresh start, as in the app
            result = await LocalSpeech.shared.transcribe(sound.samples, .arabic)
        }
        guard let heard = result else {
            event("Hören ging nicht")
            record.pieces.append(.init(from: sound.from, to: sound.to, text: "", sure: 0, took: 0, poor: true))
            unclear = true
            save()
            return
        }
        let poor = SpeechTrust.judge(text: heard.text, sure: heard.sure, tokens: heard.tokens, seconds: seconds) == .poor
        record.pieces.append(.init(from: sound.from, to: sound.to, text: heard.text, sure: heard.sure, took: heard.took, poor: poor))
        unclear = poor
        save()   // before it is translated: nothing heard is lost
        guard !poor, !heard.text.isEmpty else { return }
        open.append(Said(text: heard.text, from: sound.from, to: sound.to, arabicAfter: now - sound.to, took: heard.took))
        // Two or three pieces together, as measured: more of the sentence is there.
        if open.count == 3 || open.reduce(0, { $0 + $1.to - $1.from }) >= 20 { close() } else {
            // Only words count: noise without words does not hold the last sentence back.
            pause?.cancel()
            pause = Task {
                try? await Task.sleep(for: .seconds(26))
                if !Task.isCancelled { self.close() }
            }
        }
    }

    private func close() {
        pause?.cancel(); pause = nil
        guard !open.isEmpty else { return }
        waiting += 1
        units?.yield(Unit(said: open, before: Array(past.suffix(2))))
        past = Array((past + open.map(\.text)).suffix(2))
        open = []
    }

    private func translate(_ unit: Unit) async {
        let arabic = unit.said.map(\.text).joined(separator: " ")
        var line = LocalRecord.Line(id: record.lines.count, from: unit.said[0].from, to: unit.said[unit.said.count - 1].to, arabic: unit.said.map(\.text))
        line.arabicAfter = unit.said[unit.said.count - 1].arabicAfter
        line.hearing = unit.said.reduce(0) { $0 + $1.took }
        var german: [String] = [], texts: [String] = [], shown: [LocalRecord.Part] = []
        let live = LocalWriting.wanted
        if live { LocalWriting.shared.parts = []; writing = line.to }
        for part in cutter.parts(arabic) {
            switch part {
            case .verses(let verses, let partly):
                german.append("„" + verses.map { QuranIndex.shared.translation(of: $0, in: "de").text }.joined(separator: " ") + "“ (Koran " + verses.map(\.id).joined(separator: ", ") + (partly ? ", ganzer Vers, gesagt wurde nur ein Teil)" : ")"))
                line.verses += verses.map(\.id)
                shown.append(.init(verses: verses.map(\.id), partly: partly))
                if live { LocalWriting.shared.parts = shown }
            case .text(let all):
                // First the known hadiths, in what is left the known sentences.
                var pieces: [(piece: FormulaCutter.Part, hadith: LocalRecord.Part?)] = []
                for part in HadithCutter.shared.parts(all, before: (unit.before + texts).joined(separator: " ")) {
                    switch part {
                    case .text(let words):
                        for piece in FormulaCutter.shared.parts(words) { pieces.append((piece, nil)) }
                    case .hadith(let h, let said, let marks):
                        pieces.append((.fixed(arabic: said, german: h.german + " (" + h.source + ", HadeethEnc.com)"),
                                       LocalRecord.Part(arabic: said, german: h.german, hadith: h.id, said: marks.map { [$0.lowerBound, $0.upperBound] })))
                    }
                }
                for (piece, hadith) in pieces {
                    let text: String
                    switch piece {
                    case .fixed(let said, let known):
                        // Known by heart: no model, nothing to wait for.
                        texts.append(said)
                        german.append(known)
                        shown.append(hadith ?? .init(arabic: said, german: known, fixed: true))
                        if firstWords == nil { firstWords = now - line.to }
                        if live { LocalWriting.shared.parts = shown }
                        continue
                    case .text(let own): text = own
                    }
                    let before = texts.isEmpty ? unit.before : unit.before + [texts.joined(separator: " ")]
                    texts.append(text)
                    if live { LocalWriting.shared.parts = shown + [.init(arabic: text)] }
                    let place = shown.count, end = line.to
                    var soFar: (@Sendable (String) -> Void)?
                    if live { soFar = { words in Task { @MainActor in self.wrote(words, place, of: end) } } }
                    guard let done = await run(PhonePrompt.german(text, before: before), soFar) else {
                        line.failed = true
                        shown.append(.init(arabic: text, german: "(nicht übersetzt)"))
                        continue
                    }
                    let clean = PhonePrompt.clean(done.text) + (done.cut ? " […]" : "")
                    if done.cut { event("Übersetzung zu lang, Ende fehlt") }
                    german.append(clean)
                    shown.append(.init(arabic: text, german: clean))
                    if live { LocalWriting.shared.parts = shown }
                    line.reading += done.promptSeconds; line.writing += done.seconds
                    line.readTokens += done.promptTokens; line.writtenTokens += done.tokens
                }
            }
        }
        // Nothing of its own: the rest of the verse shown just before.
        line.german = german.isEmpty ? "(weiter im selben Vers)" : german.joined(separator: " ")
        line.parts = shown
        line.germanAfter = now - line.to
        line.usedMB = SecondEar.used; line.freeMB = Self.free
        line.heat = ProcessInfo.processInfo.thermalState.rawValue
        line.battery = UIDevice.current.batteryLevel
        line.firstAfter = firstWords
        firstWords = nil
        record.lines.append(line)
        writing = nil; LocalWriting.shared.parts = []
        waiting -= 1
        save()
    }

    private var firstWords: Double?

    /// Late news from a text that is finished already is dropped.
    private func wrote(_ words: String, _ place: Int, of end: Double) {
        guard writing == end, LocalWriting.shared.parts.count == place + 1, LocalWriting.shared.parts[place].verses.isEmpty else { return }
        let german = PhonePrompt.soFar(words)
        guard !german.isEmpty else { return }
        if firstWords == nil { firstWords = now - end }
        LocalWriting.shared.parts[place].german = german
    }

    /// Not while the app is away: the graphics chip is locked then. What was
    /// heard meanwhile is translated when it is open again.
    private func run(_ request: String, _ soFar: (@Sendable (String) -> Void)?) async -> LocalTranslator.Done? {
        for _ in 0..<3 {
            while UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(300)) }
            if let done = await LocalTranslator.shared.translate(request, soFar: soFar) { return done }
            event("Übersetzen ging nicht, neuer Versuch")
            try? await Task.sleep(for: .seconds(1))
        }
        return nil
    }

    #if DEBUG
    /// Nothing is heard: sentences for minutes, for the tests of scrolling back.
    func stream() {
        guard state == .idle else { return }
        record = LocalRecord(); state = .running
        Task {
            for n in 1...90 {
                let from = Double(n - 1) * 10, to = Double(n) * 10, arabic = "الجملة رقم واعلموا رحمكم الله أن هذه الدنيا دار ممر"
                let german = "Satz \(n): Jeder Tag, der vergeht, bringt uns der Begegnung mit Allah näher."
                record.pieces.append(.init(from: from, to: to, text: arabic, sure: 0, took: 0, poor: false))
                if n > 12 { try? await Task.sleep(for: .seconds(1)) }
                writing = to
                LocalWriting.shared.parts = [.init(arabic: arabic, german: "")]
                for part in 1...4 where n > 12 {
                    LocalWriting.shared.parts[0].german = String(german.prefix(german.count * part / 4))
                    try? await Task.sleep(for: .milliseconds(250))
                }
                var line = LocalRecord.Line(id: n - 1, from: from, to: to, arabic: [arabic])
                line.german = german
                record.lines.append(line)
                writing = nil; LocalWriting.shared.parts = []
            }
        }
    }
    #endif

    // MARK: Files

    private func event(_ what: String) {
        guard state != .idle else { return }
        record.events.append(String(format: "%.0f s: ", now) + what)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return encoder
    }()

    static func read(_ url: URL) -> LocalRecord? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return (try? Data(contentsOf: url)).flatMap { try? decoder.decode(LocalRecord.self, from: $0) }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let url = Self.folder.appendingPathComponent(record.name)
        try? Self.encoder.encode(record).write(to: url.appendingPathExtension("json"), options: .atomic)
        try? record.readable.write(to: url.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
    }

    #if DEBUG
    /// For LocalModeTests: a hadith as it stands in the archive, without an imam's words.
    static func saveSample() {
        var record = LocalRecord(), line = LocalRecord.Line(id: 0, from: 4, to: 24, arabic: ["من نفس عن مؤمن كربة من كرب الدنيا، نفس الله عنه كربة من كرب يوم القيامة، ومن يسر على معسر، يسر الله عليه في الدنيا والآخرة."])
        record.begun = Date(timeIntervalSince1970: 1_798_800_000)
        line.parts = HadithCutter.shared.parts(line.arabic[0]).compactMap {
            guard case .hadith(let h, let said, let marks) = $0 else { return nil }
            return .init(arabic: said, german: h.german, hadith: h.id, said: marks.map { [$0.lowerBound, $0.upperBound] })
        }
        line.parts?.insert(.init(arabic: "أيها الناس", german: "O ihr Menschen!"), at: 0)
        record.lines = [line]
        record.pieces = [.init(from: 4, to: 24, text: line.arabic[0], sure: 0, took: 1, poor: false)]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? encoder.encode(record).write(to: folder.appendingPathComponent(record.name + ".json"), options: .atomic)
    }
    #endif

    func list() {
        let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        saved = all.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Text, everything measured, and the sound if there is one.
    static func files(_ url: URL) -> [URL] {
        let bare = url.deletingPathExtension()
        return [bare.appendingPathExtension("txt"), url] + (sound(url).map { [$0] } ?? [])
    }

    static func sound(_ url: URL) -> URL? {
        ["m4a", "wav"].map { url.deletingPathExtension().appendingPathExtension($0) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func deleteSound(_ url: URL) {
        while let sound = Self.sound(url), (try? FileManager.default.removeItem(at: sound)) != nil {}
        list()
    }

    /// Makes the finished recordings small, one after the other.
    private func pack() {
        guard !packing else { return }
        let now = tape == nil ? nil : record.name
        let all = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        let big = all.filter { $0.pathExtension == "wav" && $0.deletingPathExtension().lastPathComponent != now && !packed.contains($0.lastPathComponent) }
        guard !big.isEmpty else { return }
        packing = true
        packed.formUnion(big.map(\.lastPathComponent))   // once each: one that cannot be made small stays
        Task {
            for wav in big {
                guard let louder = await Task.detached(priority: .utility, operation: { LocalSound.pack(wav) }).value else { continue }
                // To run the same sound again exactly as it was heard.
                let url = wav.deletingPathExtension().appendingPathExtension("json")
                guard var old = Self.read(url) else { continue }
                old.events.append(String(format: "Ton als m4a, %.1f dB lauter als gehört", louder))
                try? Self.encoder.encode(old).write(to: url, options: .atomic)
            }
            self.packing = false
            self.list()
            self.pack()   // one that ended meanwhile
        }
    }

    func delete(_ url: URL) {
        deleteSound(url)
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.deletingPathExtension().appendingPathExtension("txt"))
        list()
    }

    private static var machine: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }
}

/// Cuts the sound into pieces, in the order it comes, off the main thread.
private final class Ears: @unchecked Sendable {
    private let queue = DispatchQueue(label: "khutba.ears", qos: .userInitiated)
    private let chunker = SpeechChunker()
    private let piece: ([Float], Double, Double) -> Void
    private let ended: () -> Void
    private let begun = ProcessInfo.processInfo.systemUptime
    private var over = false
    private var player: Task<Void, Never>?

    init(_ piece: @escaping ([Float], Double, Double) -> Void, ended: @escaping () -> Void) {
        self.piece = piece
        self.ended = ended
    }

    func add(_ samples: [Float]) {
        let at = ProcessInfo.processInfo.systemUptime - begun
        queue.async {
            guard !self.over else { return }
            for chunk in self.chunker.append(samples) {
                let to = max(0, at - Double(self.chunker.unfinished.count) / 16_000)
                self.piece(chunk, max(0, to - Double(chunk.count) / 16_000), to)
            }
        }
    }

    /// Does not wait for the end of the sentence: that comes after the pause or never.
    func pause() {
        let at = ProcessInfo.processInfo.systemUptime - begun
        queue.async {
            guard !self.over, let rest = self.chunker.flush() else { return }
            self.piece(rest, max(0, at - Double(rest.count) / 16_000), at)
        }
    }

    func finish() {
        player?.cancel()
        let at = ProcessInfo.processInfo.systemUptime - begun
        queue.async {
            guard !self.over else { return }
            self.over = true
            if let rest = self.chunker.flush() { self.piece(rest, max(0, at - Double(rest.count) / 16_000), at) }
            self.ended()
        }
    }

    func played() async { await player?.value }

    /// 16 kHz, mono. As fast as it was spoken.
    func play(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url), file.processingFormat.sampleRate == 16_000, file.processingFormat.channelCount == 1,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4_000) else { return false }
        player = Task.detached { [weak self] in
            let begun = ProcessInfo.processInfo.systemUptime
            var sent = 0
            while !Task.isCancelled, file.framePosition < file.length {
                guard (try? file.read(into: buffer, frameCount: 4_000)) != nil, buffer.frameLength > 0, let data = buffer.floatChannelData else { break }
                let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
                sent += samples.count
                let wait = begun + Double(sent) / 16_000 - ProcessInfo.processInfo.systemUptime
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                self?.add(samples)
            }
        }
        return true
    }
}

/// Measures without a hand on the phone, started from the Mac:
///   -localBench YES    Documents/bench.wav (16 kHz, mono), at its own speed
/// Prints, and writes Documents/localbench.txt.
@MainActor
enum LocalBench {
    static var asked: Bool { UserDefaults.standard.bool(forKey: "localBench") }

    private static var lines: [String] = []
    private static func note(_ line: String) {
        lines.append(line)
        print("BENCH", line)
        try? lines.joined(separator: "\n").write(to: URL.documentsDirectory.appendingPathComponent("localbench.txt"), atomically: true, encoding: .utf8)
    }
    private static func f(_ x: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", x) }
    private static func rate(_ tokens: Int, _ seconds: Double) -> String { f(Double(tokens) / max(seconds, 0.01)) + " t/s" }
    private static var phone: String {
        let d = UIDevice.current
        let memory = "used \(SecondEar.used) MB, free \(LocalKhutbah.free) MB"
        return memory + ", heat \(ProcessInfo.processInfo.thermalState.rawValue), battery \(Int(d.batteryLevel * 100)), charging \(d.batteryState.rawValue)"
    }

    private static func tell(_ l: LocalRecord.Line, waiting: Int) {
        var t = "\(l.id): \(f(l.from, 0)) to \(f(l.to, 0)) s, German after \(f(l.germanAfter)) s"
        if let first = l.firstAfter { t += ", first words after \(f(first)) s" }
        t += ", read \(l.readTokens) in \(f(l.reading)) s, wrote \(l.writtenTokens) in \(f(l.writing)) s = " + rate(l.writtenTokens, l.writing)
        t += ", hearing \(f(l.hearing)) s, waiting \(waiting), used \(l.usedMB), free \(l.freeMB), heat \(l.heat), battery \(Int(l.battery * 100))"
        note(t + (l.failed ? ", FAILED" : ""))
    }

    private static func sum(_ name: String, _ l: [LocalRecord.Line]) {
        guard !l.isEmpty else { return }
        let after = l.map(\.germanAfter).sorted()
        var read = 0, wrote = 0, reading = 0.0, writing = 0.0, spoken = 0.0
        for x in l { read += x.readTokens; wrote += x.writtenTokens; reading += x.reading; writing += x.writing; spoken += x.to - x.from }
        var t = "\(name): \(l.count) texts, German after \(f(after[after.count / 2])) s in the middle, at most \(f(after[after.count - 1])) s"
        t += ", wrote " + rate(wrote, writing) + ", read " + rate(read, reading)
        note(t + ", translating \(f(100 * (reading + writing) / max(spoken, 1), 0)) % of the time")
    }

    static func run() async {
        lines = []
        let k = LocalKhutbah.shared
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        note("iOS \(UIDevice.current.systemVersion), " + phone)

        // 1. The translator alone, cold.
        let loading = Date()
        if let why = await k.load() { note("END " + why + " " + phone); return }
        note("both loaded in \(f(Date().timeIntervalSince(loading))) s, " + phone)
        let before = ["أيها المسلمون، إن الصبر على الشدائد من صفات المؤمنين", "وقد أمرنا الله تعالى بالإحسان إلى الوالدين والجيران واليتامى والمساكين"]
        let text = "فاحرصوا رحمكم الله على صلة الأرحام وعلى حسن الخلق مع الناس جميعا، فإن الكلمة الطيبة صدقة، ومن أحسن إلى جاره وأهله وجد أثر ذلك في بيته وفي أولاده، ومن أساء إليهم خسر خيرا كثيرا في الدنيا والآخرة"
        for i in 1...5 {
            guard let d = await LocalTranslator.shared.translate(PhonePrompt.german(text, before: before)) else { note("END translating failed, " + phone); return }
            note("alone \(i): read \(d.promptTokens) in \(f(d.promptSeconds)) s = " + rate(d.promptTokens, d.promptSeconds) + ", wrote \(d.tokens) in \(f(d.seconds)) s = " + rate(d.tokens, d.seconds) + ", " + phone)
            if i == 1 { note(d.text) }
        }

        // 2. As in the mosque: listening and translating at the same time.
        let sound = URL.documentsDirectory.appendingPathComponent("bench.wav")
        LocalSpeech.shared.end()   // start() counts again
        guard FileManager.default.fileExists(atPath: sound.path) else { LocalTranslator.shared.unload(); note("END no sound"); return }
        await k.start(file: sound)
        guard k.state == .running else { note("END \(k.state)"); return }
        let watch = Task {
            var told = 0
            while !Task.isCancelled {
                let all = k.record.lines
                for l in all.dropFirst(told) { tell(l, waiting: k.waiting) }
                told = all.count
                try? await Task.sleep(for: .seconds(2))
            }
        }
        await k.played()
        let end = Date()
        await k.stop()
        note("after the end \(f(Date().timeIntervalSince(end))) s of work were left")
        try? await Task.sleep(for: .seconds(3))
        watch.cancel()
        let all = k.record.lines, quarter = max(1, all.count / 4)
        sum("first quarter", Array(all.prefix(quarter)))
        sum("last quarter", Array(all.suffix(quarter)))
        sum("all", all)
        k.record.events.forEach(note)
        let used = all.map(\.usedMB).max() ?? 0, free = all.map(\.freeMB).min() ?? 0, heat = all.map(\.heat).max() ?? 0
        let failed = all.filter(\.failed).count, verses = all.reduce(0) { $0 + $1.verses.count }
        note("END most memory \(used) MB, least free \(free) MB, most heat \(heat), failed \(failed), verses \(verses), " + phone)
    }
}

// MARK: The screen

struct LocalKhutbahView: View {
    @ObservedObject private var k = LocalKhutbah.shared
    @AppStorage("localArabic") private var arabic = false
    @AppStorage("localSize") private var size = 20.0
    @AppStorage("localPlain") private var plain = false
    @State private var askStop = false

    var body: some View {
        NavigationStack {
            Group {
                switch k.state {
                case .running, .ending: reading
                default: start
                }
            }
            .navigationTitle("Khutbah lokal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("Arabisch zeigen", isOn: $arabic)
                        Button("Größer", systemImage: "textformat.size.larger") { size = min(size + 3, 38) }
                        Button("Kleiner", systemImage: "textformat.size.smaller") { size = max(size - 3, 14) }
                        Button("Normales Design", systemImage: "sparkles") { plain = false }
                    } label: { Text(verbatim: "AA").ink(.second).foregroundStyle(InkColor.ink).frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(Text(verbatim: "Textgröße und Ansicht"))
                }
            }
            .background(InkColor.paper.ignoresSafeArea())
            .toolbarBackground(InkColor.paper, for: .navigationBar)
        }
        .ink(.body)
        .tint(InkColor.ink)
        .preferredColorScheme(.dark)
    }

    private var start: some View {
        List {
            Section {
                if case .failed(let why) = k.state { Text(why).foregroundStyle(InkColor.ink) }
                Button { Task { await k.start() } } label: {
                    HStack {
                        if k.state == .loading { ProgressView().padding(.trailing, 6) }
                        Text(k.state == .loading ? "Modelle werden geladen" : "Khutbah starten")
                    }
                }
                .buttonStyle(InkButton(.main))
                .disabled(k.state == .loading)
            } footer: {
                Text("Arabisch nach Deutsch, ganz auf diesem iPhone und ohne Internet. Lass die App offen und den Bildschirm an, sonst wartet die Übersetzung. Text und Ton bleiben auf diesem iPhone, bis du sie teilst oder löschst.")
                    .ink(.small).foregroundStyle(InkColor.quiet)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if !k.saved.isEmpty {
                Section("Gespeichert") {
                    ForEach(k.saved, id: \.self) { url in
                        HStack {
                            Text(url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "khutbah-", with: ""))
                            Spacer()
                            ShareLink(items: LocalKhutbah.files(url)) { Text("Share").fontWeight(.semibold).frame(minHeight: 44) }
                                .buttonStyle(.borderless)
                                .disabled(k.packing)
                        }
                    }
                    .onDelete { rows in for url in rows.map({ k.saved[$0] }) { k.delete(url) } }
                }
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(InkColor.line)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var reading: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if k.record.lines.isEmpty { Text("Hört zu. Der erste Text kommt nach etwa einer halben Minute.").foregroundStyle(InkColor.quiet) }
                    ForEach(k.record.lines) { line in
                        VStack(alignment: .leading, spacing: 6) {
                            if arabic {
                                Text(line.arabic.joined(separator: " ")).font(.system(size: size * 0.9)).foregroundStyle(InkColor.quiet)
                                    .frame(maxWidth: .infinity, alignment: .trailing).environment(\.layoutDirection, .rightToLeft)
                            }
                            Text(line.failed && line.german.isEmpty ? "(nicht übersetzt)" : line.german).font(.system(size: size)).foregroundStyle(InkColor.ink)
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(28)
            }
            .onChange(of: k.record.lines.count) { withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Text(status).ink(.small).foregroundStyle(InkColor.quiet)
                if k.state == .running {
                    Button(k.paused ? "Weiter" : "Pause") { if k.paused { k.goOn() } else { k.hold() } }.buttonStyle(InkButton(.quiet))
                }
                Button(k.state == .ending ? "Letzte Sätze werden übersetzt" : "Beenden") { askStop = true }
                    .buttonStyle(InkButton(.outline)).disabled(k.state == .ending)
            }
            .frame(maxWidth: .infinity).padding(.horizontal, 28).padding(.vertical, 8).background(InkColor.paper.ignoresSafeArea(edges: .bottom))
        }
        .confirmationDialog("Khutbah beenden?", isPresented: $askStop, titleVisibility: .visible) {
            Button("Beenden und speichern", role: .destructive) { Task { await k.stop() } }
        }
    }

    private var status: String {
        if k.paused { return "Pausiert, es wird nichts übersetzt" }
        if k.micPaused { return "Das Mikrofon ist gerade weg (Anruf?)" }
        guard let last = k.record.lines.last else { return "Mikrofon an" }
        let heat = ["kühl", "warm", "heiß", "zu heiß"][min(max(last.heat, 0), 3)]
        return "Deutsch nach \(Int(last.germanAfter)) s · \(k.waiting) warten · iPhone \(heat)"
    }
}
#endif
