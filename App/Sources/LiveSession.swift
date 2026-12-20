import Foundation
import KhutbaCore
import UIKit

@MainActor
final class LiveSession: ObservableObject {

    enum State: Equatable { case idle, listening, finishing }

    @Published private(set) var state: State = .idle
    @Published private(set) var items: [TranscriptItem] = []
    @Published private(set) var pendingArabic: String = ""
    @Published private(set) var level: Float = 0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published var errorMessage: String?

    private let assembler = TranscriptAssembler(quran: .shared)
    private let audio = AudioCapture()
    private var pipe: ChunkPipe?
    private var chunkContinuation: AsyncStream<[Float]>.Continuation?
    private var pipeline: Task<Void, Never>?
    private var timer: Timer?
    private var startDate: Date?
    private var demoTask: Task<Void, Never>?

    var isDemo: Bool { UserDefaults.standard.bool(forKey: "demoMode") }

    // MARK: Start / stop

    func toggle() {
        switch state {
        case .idle: Task { await start() }
        case .listening: stop()
        case .finishing: break
        }
    }

    func start() async {
        errorMessage = nil
        assembler.reset()
        items = []
        pendingArabic = ""
        if isDemo { startDemo(); return }

        guard await AudioCapture.requestPermission() else {
            errorMessage = "Microphone access is off. Turn it on in Settings › Khutba Live."
            return
        }
        let client = BackendClient.fromSettings()
        let (stream, cont) = AsyncStream<[Float]>.makeStream(bufferingPolicy: .unbounded)
        chunkContinuation = cont
        pipeline = Task { [weak self] in
            for await chunk in stream {
                await self?.process(chunk: chunk, client: client)
            }
            await self?.finishTranslation(client: client)
        }

        let pipe = ChunkPipe(onChunk: { cont.yield($0) },
                             onLevel: { [weak self] lvl in Task { @MainActor in self?.level = lvl } },
                             onEnd: { cont.finish() })
        self.pipe = pipe
        audio.onSamples = pipe.feed
        audio.onInterruption = { [weak self] in
            Task { @MainActor in self?.stop() }
        }
        do {
            try audio.start()
        } catch {
            errorMessage = "Could not start the microphone: \(error.localizedDescription)"
            cont.finish()
            return
        }
        UIApplication.shared.isIdleTimerDisabled = true
        state = .listening
        startClock()
    }

    func stop() {
        guard state == .listening else { return }
        UIApplication.shared.isIdleTimerDisabled = false
        timer?.invalidate()
        level = 0
        if demoTask != nil {
            demoTask?.cancel(); demoTask = nil
            state = .idle
            return
        }
        state = .finishing
        audio.stop()
        pipe?.finish()
        pipe = nil
    }

    // MARK: Pipeline (runs chunks strictly in order)

    private func process(chunk: [Float], client: BackendClient) async {
        do {
            let wav = WAVEncoder.encode(chunk)
            let text = try await client.transcribe(wav: wav)
            if let req = assembler.add(transcript: text) {
                pendingArabic = assembler.pending
                let resp = try await client.translate(req)
                assembler.apply(resp, for: req)
            }
            publish()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finishTranslation(client: BackendClient) async {
        if let req = assembler.flushRequest() {
            do {
                let resp = try await client.translate(req)
                assembler.apply(resp, for: req)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        publish()
        state = .idle
    }

    private func publish() {
        items = assembler.items
        pendingArabic = assembler.pending
    }

    private func startClock() {
        startDate = Date()
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let s = self.startDate else { return }
                self.elapsed = Date().timeIntervalSince(s)
            }
        }
    }

    var exportText: String { assembler.exportText() }

    // MARK: Demo mode (no server needed; used for screenshots and App Review)

    private func startDemo() {
        state = .listening
        startClock()
        let script = DemoScript.responses
        demoTask = Task { [weak self] in
            for (arabic, response) in script {
                guard let self, !Task.isCancelled else { return }
                for step in 0..<12 {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    self.level = Float.random(in: 0.25...0.8) * (step % 3 == 0 ? 0.6 : 1)
                }
                guard let req = self.assembler.add(transcript: arabic) else { continue }
                self.pendingArabic = self.assembler.pending
                try? await Task.sleep(nanoseconds: 500_000_000)
                self.assembler.apply(response, for: req)
                self.publish()
            }
        }
    }

    /// Fills the screen at once; used by the screenshot job.
    func loadDemoInstantly() {
        assembler.reset()
        for (arabic, response) in DemoScript.responses {
            if let req = assembler.add(transcript: arabic) { assembler.apply(response, for: req) }
        }
        publish()
        pendingArabic = "واعلموا رحمكم الله أن"
        state = .listening
        level = 0.55
        elapsed = 754
    }
}

enum DemoScript {
    static let responses: [(String, TranslateResponse)] = [
        ("إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا",
         TranslateResponse(segments: [
            .init(arabic: "إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا",
                  english: "All praise is due to Allah. We praise Him, seek His help and His forgiveness, and we seek refuge in Allah from the evils of our own selves.",
                  isQuran: false)], remainder: "")),
        ("يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون",
         TranslateResponse(segments: [
            .init(arabic: "يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون",
                  english: "", isQuran: true)], remainder: "")),
        ("أيها الناس إن الدنيا دار ممر والآخرة دار مقر فخذوا من ممركم لمقركم",
         TranslateResponse(segments: [
            .init(arabic: "أيها الناس إن الدنيا دار ممر والآخرة دار مقر فخذوا من ممركم لمقركم",
                  english: "O people, this world (dunya) is a place of passing, and the Hereafter (akhirah) is the place of staying, so take from your passage provision for your stay.",
                  isQuran: false)], remainder: "")),
        ("قل هو الله أحد الله الصمد",
         TranslateResponse(segments: [
            .init(arabic: "قل هو الله أحد الله الصمد", english: "", isQuran: true)], remainder: ""))
    ]
}

/// Runs the chunker off the main thread, fed straight from the audio callback.
final class ChunkPipe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "khutba.audio")
    private let chunker = SpeechChunker()
    private let onChunk: @Sendable ([Float]) -> Void
    private let onLevel: @Sendable (Float) -> Void
    private let onEnd: @Sendable () -> Void

    init(onChunk: @escaping @Sendable ([Float]) -> Void,
         onLevel: @escaping @Sendable (Float) -> Void,
         onEnd: @escaping @Sendable () -> Void) {
        self.onChunk = onChunk
        self.onLevel = onLevel
        self.onEnd = onEnd
    }

    func feed(_ samples: [Float]) {
        queue.async {
            for c in self.chunker.append(samples) { self.onChunk(c) }
            self.onLevel(self.chunker.level)
        }
    }

    func finish() {
        queue.async {
            if let rest = self.chunker.flush() { self.onChunk(rest) }
            self.onEnd()
        }
    }
}
