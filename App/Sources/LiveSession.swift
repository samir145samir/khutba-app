import Foundation
import KhutbaCore
import UIKit
import MapKit

/// Finds the live khutbah where the phone is (by location) and shows its
/// text. Recording only starts when the person taps "Start recording"; the
/// server then lets exactly one phone per place upload audio.
@MainActor
final class LiveSession: ObservableObject {

    enum Status: Equatable { case idle, locating, noSession, connecting, waiting, live }

    @Published private(set) var status: Status = .idle
    @Published private(set) var isHost = false
    /// The person tapped "Start recording" (may still wait for another host).
    @Published private(set) var wantsToHost = false
    @Published private(set) var listeners = 0
    @Published private(set) var items: [TranscriptItem] = []
    @Published private(set) var pendingArabic: String = ""
    @Published private(set) var level: Float = 0
    @Published var errorMessage: String?
    /// Too much echo or murmur: the server translates nothing until it is better.
    @Published private(set) var soundTooPoor = false
    @Published private(set) var isDemo = false
    @Published private(set) var locationDenied = false

    private let assembler = TranscriptAssembler(quran: .shared)
    private let location = LocationProvider()
    private var client: SessionClient?
    private var audio: AudioCapture?
    private var pipe: ChunkPipe?
    private var uploader: Task<Void, Never>?
    private var uploaderSession: String?
    /// Recordings whose last chunks are not at the server yet.
    private var uploadsRunning = 0
    /// A call or Siri has the microphone; recording goes on afterwards.
    private var micPaused = false
    private var pausedTask = UIBackgroundTaskIdentifier.invalid
    private var demoTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private let levelBox = LevelBox()
    @Published private(set) var sessionID: String?
    /// Code of the running test run (Settings › Advanced › Test run).
    @Published private(set) var testCode: String?
    private var testRun: TestRun?
    /// Name of the mosque (Apple Maps) or street of the running khutbah.
    @Published private(set) var placeName: String?

    // MARK: Finding the session

    /// Called when the app comes to the foreground: read along if a khutbah
    /// is live nearby. Never records by itself.
    func start() async {
        guard status == .idle || status == .noSession else { return }
        errorMessage = nil
        if UserDefaults.standard.bool(forKey: "demoMode") { startDemo(); return }
        let config = ServerConfig.current()
        guard config.isConfigured else {
            errorMessage = String(localized: "No server is set up yet. Turn on Demo mode in Settings to try the app.")
            return
        }
        if let fixed = config.fixedSessionID { connect(to: fixed); return }
        // The iOS question only ever comes after the explainer screen.
        guard LocationGate.shared.allowed else { return }
        await findSession(create: false)
    }

    private func findSession(create: Bool) async {
        let config = ServerConfig.current()
        if status != .noSession { status = .locating }
        do {
            let here = try await location.currentLocation()
            locationDenied = false
            if placeName == nil {
                // Recording starts a new khutbah: its mosque name is needed right away.
                if create { placeName = await Self.namePlace(here) }
                else { Task { self.placeName = await Self.namePlace(here) } }
            }
            let res = try await Directory.locate(config, lat: here.coordinate.latitude,
                                                 lon: here.coordinate.longitude, create: create, place: placeName)
            if let sid = res.session {
                connect(to: sid)
            } else {
                status = .noSession
                pollForSession()
            }
        } catch let e as LocationProvider.LocationError {
            locationDenied = e == .denied
            errorMessage = e.localizedDescription
            status = .noSession
        } catch {
            errorMessage = String(localized: "Could not reach the server. Check your internet connection.")
            status = .noSession
            pollForSession()
        }
    }

    /// While nothing is live nearby, look again now and then, so the text
    /// appears as soon as someone starts recording.
    private func pollForSession() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let self, !Task.isCancelled, self.status == .noSession, !self.wantsToHost else { return }
                await self.findSession(create: false)
                if self.status != .noSession { return }
            }
        }
    }

    private func connect(to sessionID: String) {
        if self.sessionID != sessionID {
            assembler.reset()
            publish()
        }
        self.sessionID = sessionID
        pollTask?.cancel()
        client?.disconnect()
        var cfg = ServerConfig.current()
        cfg.sessionID = sessionID
        let c = SessionClient(config: cfg)
        let box = levelBox
        c.levelProvider = { box.value }
        c.onMessage = { [weak self] msg in Task { @MainActor in self?.handle(msg) } }
        c.onConnectionChange = { [weak self] up in
            Task { @MainActor in
                guard let self else { return }
                if !up && self.status != .idle { self.status = .connecting }
            }
        }
        client = c
        status = .connecting
        c.connect()
        if wantsToHost { c.setCanHost(true) }
    }

    // MARK: Start / stop recording (the only button)

    func startRecording() async {
        errorMessage = nil
        guard await AudioCapture.requestPermission() else {
            errorMessage = String(localized: "Microphone access is off. Turn it on in Settings › Open Khutbah.")
            return
        }
        wantsToHost = true
        if let client {
            client.setCanHost(true)
            capture(uploading: isHost)
            return
        }
        let config = ServerConfig.current()
        if let fixed = config.fixedSessionID { connect(to: fixed); return }
        await findSession(create: true)
    }

    /// The last words go to the server first; only then may another phone
    /// take over. The other way round the server would refuse them.
    func stopRecording() {
        wantsToHost = false
        let client = client
        endCapture()
        micPaused = false
        guard uploadsRunning > 0 else { client?.setCanHost(false); return }
        // Keeps running for a moment if the phone is locked right after Stop.
        let app = UIApplication.shared
        var background = UIBackgroundTaskIdentifier.invalid
        background = app.beginBackgroundTask { app.endBackgroundTask(background); background = .invalid }
        Task { [weak self] in
            // At most 8 s: offline, a waiting backup phone must take over.
            for _ in 0..<80 {
                guard let self, self.uploadsRunning > 0 else { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            // Tapped Translate again meanwhile: stay the recording phone.
            if self?.wantsToHost != true { client?.setCanHost(false) }
            if background != .invalid { app.endBackgroundTask(background) }
        }
    }

    func leave() {
        micPaused = false
        soundTooPoor = false
        sessionID = nil
        placeName = nil
        demoTask?.cancel(); demoTask = nil
        pollTask?.cancel(); pollTask = nil
        endCapture()
        wantsToHost = false
        client?.disconnect(); client = nil
        status = .idle
        isDemo = false
        isHost = false
    }

    func restart() async {
        leave()
        assembler.reset()
        publish()
        await start()
    }

    private func handle(_ msg: ServerMessage) {
        switch msg {
        case .role(let host):
            isHost = host
            if host && wantsToHost { capture(uploading: true) }
            else if host { client?.setCanHost(false) }
            else if wantsToHost { capture(uploading: false) }   // backup phone
            else { endCapture() }
            if status == .connecting { status = items.isEmpty ? .waiting : .live }
        case .backlog(let segs, let pending):
            assembler.replaceAll(with: segs, pending: pending)
            publish()
            saveManuscript()
            status = items.isEmpty && pending.isEmpty ? .waiting : .live
        case .segments(let segs):
            assembler.ingest(segs)
            publish()
            saveManuscript()
            status = .live
        case .pending(let text):
            assembler.setPending(text)
            pendingArabic = text
            if !text.isEmpty { status = .live }
        case .listeners(let n):
            listeners = n
        case .sound(let ok):
            soundTooPoor = !ok
        case .notice(let text):
            errorMessage = text
        case .reset:
            assembler.reset()
            publish()
            status = .waiting
        }
    }

    /// Links to share the live khutbah: browser reading (works on Android)
    /// and the big-screen view for a TV in the mosque.
    var shareLinks: (reader: URL, tv: URL, code: String)? {
        guard let sessionID, let base = ServerConfig.current().baseURL else { return nil }
        let code = String(sessionID.replacingOccurrences(of: "-", with: "").prefix(6)).uppercased()
        return (base.appendingPathComponent("j/\(code)"), base.appendingPathComponent("tv/\(code)"), code)
    }

    /// Statistics page of the mosque where this khutbah takes place.
    var mosqueReportURL: URL? {
        guard let sessionID else { return nil }
        return ServerConfig.current().baseURL?.appendingPathComponent("r/\(sessionID)")
    }

    /// Every khutbah followed is kept in the library (updated as it grows).
    private func saveManuscript() {
        guard !isDemo, let sessionID else { return }
        ManuscriptStore.shared.record(sessionID: sessionID, place: placeName, segments: assembler.segments)
    }

    /// Read along with a live khutbah chosen on the map (no microphone).
    func readAlong(sessionID: String, place: String?) async {
        guard sessionID != self.sessionID else { return }
        leave()
        placeName = place
        connect(to: sessionID)
    }

    /// Name of the mosque at this position (Apple Maps), else the street.
    static func namePlace(_ loc: CLLocation) async -> String? {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = "mosque"
        req.resultTypes = .pointOfInterest
        req.region = MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 600, longitudinalMeters: 600)
        if let res = try? await MKLocalSearch(request: req).start() {
            let near = res.mapItems
                .map { ($0, loc.distance(from: CLLocation(latitude: $0.placemark.coordinate.latitude,
                                                          longitude: $0.placemark.coordinate.longitude))) }
                .filter { $0.1 < 250 }
                .min { $0.1 < $1.1 }
            if let name = near?.0.name { return name }
        }
        if let pm = try? await CLGeocoder().reverseGeocodeLocation(loc).first {
            return [pm.thoroughfare, pm.locality].compactMap { $0 }.joined(separator: ", ")
        }
        return nil
    }

    private func publish() {
        items = assembler.items
        pendingArabic = assembler.pending
    }

    // MARK: Audio capture (host uploads; a backup phone only keeps the last 10 s)

    /// Starts the microphone if needed and sets whether chunks are uploaded.
    /// A backup phone records into a 10 s ring buffer; when it becomes host
    /// that buffer goes out first, so nothing is lost in the switch.
    private func capture(uploading: Bool) {
        if let pipe {
            pipe.setUploading(uploading)
            markTestStart(uploading)
            return
        }
        let (stream, cont) = AsyncStream<TimedChunk>.makeStream(bufferingPolicy: .unbounded)
        let box = levelBox
        let pipe = ChunkPipe(onChunk: { cont.yield(TimedChunk(samples: $0, at: Date())) },
                             onPaused: { cont.yield(TimedChunk(samples: [], at: Date(), handOver: true)) },
                             onLevel: { [weak self] lvl in
                                 box.value = lvl
                                 Task { @MainActor in self?.level = lvl }
                             },
                             onEnd: { cont.finish() })
        let capture = AudioCapture()
        capture.onSamples = pipe.feed
        capture.onPause = { [weak self] in MainActor.assumeIsolated { self?.microphoneTaken() } }
        capture.onResume = { [weak self] in MainActor.assumeIsolated { self?.microphoneBack() } }
        #if DEBUG
        capture.testInput = AppTest.input
        #endif
        do {
            try capture.start()
        } catch {
            errorMessage = String(localized: "Could not start the microphone: \(error.localizedDescription)")
            return
        }
        audio = capture
        self.pipe = pipe
        pipe.setUploading(uploading)
        UIApplication.shared.isIdleTimerDisabled = true
        let run: TestRun? = TestRun.enabled ? TestRun() : nil
        testRun = run
        testMarked = false
        if run != nil, let code = shareLinks?.code { testCode = code }
        markTestStart(uploading)

        // Uploads strictly one after another, so the text stays in order.
        // The connection is kept here too, so the last chunk still goes out
        // when the person leaves the khutbah. After "Stop" and "Translate"
        // the chunks of the first recording go out before the new ones.
        let current = client
        let previous = uploaderSession == sessionID ? uploader : nil
        uploaderSession = sessionID
        uploadsRunning += 1
        uploader = Task { [weak self] in
            defer { self?.uploadsRunning -= 1 }
            await previous?.value
            for await chunk in stream {
                guard let client = current ?? self?.client else { continue }
                if chunk.handOver {
                    // Everything heard before the call is at the server: now a
                    // backup phone may record (unless the call is over already).
                    if self?.micPaused == true { client.setCanHost(false) }
                    continue
                }
                var trace: String?
                if let run {
                    run.write(chunk.samples)
                    trace = run.header(chunk: chunk.samples, queuedMs: Int(Date().timeIntervalSince(chunk.at) * 1000))
                    if let code = self?.shareLinks?.code { self?.testCode = code }
                }
                let wav = WAVEncoder.encode(chunk.samples)
                let id = UUID().uuidString.lowercased()
                let first = Date()
                var attempt = 0
                sending: while true {
                    attempt += 1
                    let sent = Date()
                    let result = await client.upload(wav: wav, chunkID: id, trace: trace)
                    run?.uploaded(roundTripMs: Int(Date().timeIntervalSince(sent) * 1000))
                    switch result {
                    case .ok:
                        self?.errorMessage = nil
                        break sending
                    case .notHost:
                        self?.pipe?.setUploading(false)
                        break sending
                    case .failed(let msg, let failure):
                        self?.errorMessage = msg
                        guard let wait = UploadPolicy.retryDelay(after: failure, attempt: attempt,
                                                                 age: Date().timeIntervalSince(first)) else { break sending }
                        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    }
                }
            }
        }
    }

    /// A call took the microphone. What was heard so far goes out, then a
    /// backup phone in the mosque takes over if there is one.
    private func microphoneTaken() {
        guard wantsToHost, let pipe else { return }
        micPaused = true
        level = 0
        levelBox.value = 0
        errorMessage = String(localized: "The microphone is in use, for example by a call. Listening continues afterwards.")
        pipe.pause()
        let app = UIApplication.shared
        endPausedTask()
        pausedTask = app.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.endPausedTask() } }
    }

    private func microphoneBack() {
        guard micPaused else { return }
        micPaused = false
        errorMessage = nil
        endPausedTask()
        client?.setCanHost(true)
    }

    private func endPausedTask() {
        guard pausedTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(pausedTask)
        pausedTask = .invalid
    }

    private var testMarked = false

    /// Test run: tells the server as soon as this phone records for everyone.
    private func markTestStart(_ uploading: Bool) {
        guard uploading, !testMarked, let run = testRun, let client else { return }
        testMarked = true
        if let code = shareLinks?.code { testCode = code }
        Task { await client.testMark("start", trace: run.header(chunk: [], queuedMs: 0)) }
    }

    private func endCapture() {
        guard let audio else { return }
        audio.stop()
        self.audio = nil
        pipe?.finish()
        pipe = nil
        let run = testRun
        testRun = nil
        if let run, let client { Task { await client.testMark("stop", trace: run.header(chunk: [], queuedMs: 0)) } }
        // Let the last chunk reach the file before it is closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { run?.finish() }
        level = 0
        levelBox.value = 0
        UIApplication.shared.isIdleTimerDisabled = false
    }

    var exportText: String { assembler.exportText() }

    // MARK: Demo mode (no server needed; used for screenshots and App Review)

    private func startDemo() {
        isDemo = true
        status = .waiting
        demoTask = Task { [weak self] in
            for (arabic, response) in DemoScript.responses {
                guard let self, !Task.isCancelled else { return }
                for step in 0..<12 {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    self.level = Float.random(in: 0.25...0.8) * (step % 3 == 0 ? 0.6 : 1)
                }
                self.assembler.setPending(arabic)
                self.pendingArabic = arabic
                self.status = .live
                try? await Task.sleep(nanoseconds: 600_000_000)
                self.assembler.setPending("")
                self.assembler.ingest(response.segments)
                self.publish()
            }
        }
    }

    /// Fills the screen at once; used by the screenshot job.
    func loadDemoInstantly() {
        leave()
        assembler.reset()
        for (_, response) in DemoScript.responses { assembler.ingest(response.segments) }
        publish()
        pendingArabic = "واعلموا رحمكم الله أن"
        status = .live
        isHost = true
        wantsToHost = true
        listeners = 37
        level = 0.55
    }
}

/// One chunk of speech and when it was cut (to measure waiting time).
struct TimedChunk: Sendable {
    let samples: [Float]
    let at: Date
    /// No sound: the microphone is gone, everything before this was sent.
    var handOver = false
}

/// Thread-safe holder for the latest microphone level.
final class LevelBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Float = 0
    var value: Float {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

/// Runs the chunker off the main thread, fed straight from the audio callback.
/// While not uploading (backup phone) it only keeps the last 10 seconds.
final class ChunkPipe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "khutba.audio")
    private let chunker = SpeechChunker()
    private let onChunk: @Sendable ([Float]) -> Void
    private let onLevel: @Sendable (Float) -> Void
    private let onPaused: @Sendable () -> Void
    private let onEnd: @Sendable () -> Void
    private var uploading = false
    private var ring: [Float] = []
    private let ringLimit = 16_000 * 10

    init(onChunk: @escaping @Sendable ([Float]) -> Void,
         onPaused: @escaping @Sendable () -> Void,
         onLevel: @escaping @Sendable (Float) -> Void,
         onEnd: @escaping @Sendable () -> Void) {
        self.onChunk = onChunk
        self.onLevel = onLevel
        self.onPaused = onPaused
        self.onEnd = onEnd
    }

    func feed(_ samples: [Float]) {
        queue.async {
            if self.uploading {
                for c in self.chunker.append(samples) { self.onChunk(c) }
                self.onLevel(self.chunker.level)
            } else {
                self.ring.append(contentsOf: samples)
                if self.ring.count > self.ringLimit { self.ring.removeFirst(self.ring.count - self.ringLimit) }
                self.measure(samples)
            }
        }
    }

    /// Level while buffering (the chunker is idle then).
    private var standbyLevel: Float = 0
    private func measure(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        var sum: Float = 0
        for x in samples { sum += x * x }
        standbyLevel = min(1, (sum / Float(samples.count)).squareRoot() * 12)
        onLevel(standbyLevel)
    }

    func setUploading(_ on: Bool) {
        queue.async {
            guard on != self.uploading else { return }
            self.uploading = on
            if on {
                // Becoming host: what the backup heard comes first.
                let buffered = self.ring
                self.ring = []
                for c in self.chunker.append(buffered) { self.onChunk(c) }
            } else {
                self.chunker.reset()
            }
        }
    }

    /// The microphone was taken away: do not wait for the end of the sentence.
    func pause() {
        queue.async {
            if self.uploading, let rest = self.chunker.flush() { self.onChunk(rest) }
            self.ring = []   // from before the call; would be out of place later
            self.onPaused()
        }
    }

    func finish() {
        queue.async {
            if self.uploading, let rest = self.chunker.flush() { self.onChunk(rest) }
            self.onEnd()
        }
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
