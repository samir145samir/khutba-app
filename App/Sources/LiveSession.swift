import CoreMotion
import Foundation
import KhutbaCore
import MapKit
import UIKit

/// Finds the live khutbah where the phone is (by location) and shows its
/// text. Recording only starts when the person taps "Translate"; the server
/// then lets exactly one phone per place upload audio.
@MainActor
final class LiveSession: ObservableObject {

    enum Status: Equatable { case idle, locating, noSession, connecting, waiting, live }

    /// Something the person should know, shown at the top (never in the text).
    enum Problem: Equatable { case offline, server, limit, call, noPosition, imprecise, micFailed, noServer, removed }

    /// Only Fridays are open at the moment, and today is none: nothing can be translated.
    @Published private(set) var closed = false
    /// The owner has stopped the translation for everyone, for now.
    @Published private(set) var stoppedByOwner = false
    /// What the server said about which day.
    private var openDay: (day: DateComponents, open: Bool)?

    /// The server decides (the owner chooses the days); without it nothing is closed.
    private func checkDay(_ said: Bool? = nil) {
        let calendar = Calendar(identifier: .gregorian), today = calendar.dateComponents([.year, .month, .day], from: Date())
        if let said { openDay = (today, said) }
        var open = openDay?.day == today ? openDay?.open == true : true
        #if DEBUG
        open = !UserDefaults.standard.bool(forKey: "closedDay")
        #endif
        if closed == open { closed = !open }
    }

    /// A khutbah that just ended: SavedView shows it. Without a text the
    /// start screen only says why.
    struct Finished: Equatable, Identifiable {
        let manuscript: String?
        let reason: AutoStop.Reason?
        /// Most phones that read along at the same time.
        var readers = 0
        var id: String { manuscript ?? "" }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var isHost = false
    /// The person tapped "Translate" (may still be the backup phone).
    @Published private(set) var wantsToHost = false {
        didSet { if !wantsToHost { paused = false; endsAt = nil; LockCard.shared.end() } }
    }
    /// The person has paused the translation (PauseGate).
    @Published private(set) var paused = false {
        didSet {
            guard paused != oldValue else { return }
            gate.isShut = paused
            LockCard.shared.paused = paused
            LockCard.shared.update(problem)
            if paused { Notices.shared.remindOfPause(in: PauseGate.reminder) } else { Notices.shared.withdraw(.paused) }
        }
    }
    private let gate = PauseGate()
    /// The prayer begins (PrayerStart): then the recording ends by itself, unless the person says no.
    @Published private(set) var endsAt: Date? {
        didSet {
            guard endsAt != oldValue else { return }
            endTask?.cancel(); endTask = nil
            LockCard.shared.endsAt = endsAt
            LockCard.shared.update(problem)
        }
    }
    private var endTask: Task<Void, Never>?
    private var saidNo = Date.distantPast
    /// The person reads this khutbah: text on screen, kept in the archive.
    @Published private(set) var following = UserDefaults.standard.bool(forKey: "autoRead")
    /// Somebody records at this place right now.
    @Published private(set) var isRunning = false
    @Published private(set) var listeners = 0
    @Published private(set) var items: [TranscriptItem] = []
    /// Where each block of `items` begins (see TranscriptAssembler).
    private(set) var blocks: [Int] = []
    @Published private(set) var pendingArabic: String = ""
    @Published private(set) var problem: Problem? {
        didSet {
            if problem != oldValue { LockCard.shared.update(problem) }
            if problem == .offline { writeAlone() }
        }
    }
    @Published private(set) var micDenied = false
    @Published private(set) var finished: Finished?
    /// Goes up whenever the microphone has begun to listen.
    @Published private(set) var starts = 0
    /// The app was closed in the middle of a khutbah.
    @Published private(set) var interrupted = false
    /// What is known about a khutbah at this place. The app may only be locked
    /// for an update when a search has really found none.
    enum Nearby { case searching, khutbah, nothing
        /// No position, a vague one, or no internet.
        case unsure }
    @Published private(set) var nearby: Nearby = .searching { didSet { if nearby != .searching { foundNothing = nearby == .nothing } } }
    private var searchedAt = Date.distantPast
    private var interruptedAt = Date.distantPast
    /// The search before this one had found nothing: a locked app stays locked until the new one is done.
    private var foundNothing = false
    /// Nobody here is, or could be, in the middle of a khutbah.
    var mayLock: Bool { (nearby == .nothing || nearby == .searching && foundNothing) && !isRunning && !following && !wantsToHost && !interrupted && !isDemo }
    private var mostListeners = 0
    private static let recordingKey = "recordingSince"
    /// Too much echo or murmur: the server translates nothing until it is better.
    @Published private(set) var soundTooPoor = false { didSet { if soundTooPoor != oldValue { tellCard() } } }
    /// The text goes on, but may be wrong (SoundWatch).
    @Published private(set) var soundUnclear = false
    @Published private(set) var isDemo = false
    @Published private(set) var locationDenied = false
    /// Opened with the code on the mosque's TV instead of the location.
    @Published private(set) var joinedByCode = false

    /// What the person sees of the text written on the phone (Settings).
    enum OnPhone: Equatable {
        case off, writing
        /// The sound goes to the server although the phone should write.
        case sending
        /// The phone writes again; shown for a moment.
        case back
        // No sound may be sent: the person has to know why no text comes.
        case hot, slow, failing
    }
    @Published private(set) var onPhone: OnPhone = .off { didSet { if onPhone != oldValue { tellCard() } } }
    private func tellCard() {
        LockCard.shared.stalled = soundTooPoor || onPhone == .hot || onPhone == .failing
        LockCard.shared.update(problem)
    }

    private let assembler = TranscriptAssembler(quran: .shared)
    private let location = LocationProvider()
    private var client: SessionClient?
    private var audio: AudioCapture?
    private var pipe: ChunkPipe?
    /// Writes the text on the phone.
    private var writer: PhoneWriter? {
        didSet { LockCard.shared.writes = writer != nil }
    }
    #if DEBUG
    /// For the pictures: as if this phone wrote.
    private var picturedWriting = false
    #endif
    private var uploader: Task<Void, Never>?
    /// What this phone has written and is not translated yet; the last one
    /// belongs to the recording that runs.
    private var journals: [Journal] = []
    /// Since the line is up, the server has said that another phone records.
    private var isBackup = false
    /// Recordings whose last chunks are not at the server yet.
    private var uploadsRunning = 0
    /// A call or Siri has the microphone; recording goes on afterwards.
    private var micPaused = false
    private var pausedTask = UIBackgroundTaskIdentifier.invalid
    private var demoTask: Task<Void, Never>?
    private var lookTask: Task<Void, Never>?
    /// Answers of a search that was given up in between are ignored.
    private var search = 0
    private let levelBox = LevelBox()
    /// How loud it is right now, 0 to 1: moves the branch and the red thread.
    var soundLevel: Float { levelBox.value }
    @Published private(set) var sessionID: String?
    /// Which khutbah at this place (a later one gets its own archive entry).
    private var khutbahID: String?
    /// After Stop, the last sentences still belong into the archive.
    private var archiveUntil = Date.distantPast
    /// Code of the running test run (Settings › Advanced › Test run).
    @Published private(set) var testCode: String?
    private var testRun: TestRun?
    /// The log of the last test run: some sentences only come after Stop.
    private var steps: TestRun?
    /// Name of the mosque (Apple Maps) or street of the running khutbah.
    @Published private(set) var placeName: String?
    private var placeIsMosque = false
    /// The town of that mosque, for the archive.
    private var placeCity: String?
    /// This recording knows which place it belongs to.
    private var placed = false
    /// The server knows that this phone records or keeps a backup.
    private var reachedServer = false
    private var finishedAt = Date.distantPast
    /// Stopped, but the first sentences are still on their way.
    @Published private var awaitsManuscript = false
    /// The khutbah is over, and its last words are on their way to the archive.
    var savesLastWords: Bool { awaitsManuscript && !wantsToHost && heardWords }
    /// When the last words of the text on screen were spoken.
    private var lastActive = Date()
    /// Speech after this long is a new khutbah (the server says 20 minutes).
    private static let newKhutbah: TimeInterval = 21 * 60
    /// When and where this phone last looked for the khutbah.
    private var locatedAt = Date.distantPast

    // Automatic end (see AutoStop)
    private var startedAt = Date.distantPast
    private var startedWhere: CLLocation?
    /// This khutbah is already in the phone's pass (MosquePass).
    private var hasPass = false
    private var passAsked = Date.distantPast
    /// Last position found. iOS gives none to a locked phone, but the search
    /// must go on when the internet returns.
    private var lastHere: CLLocation?
    private var askedPrecise = false
    /// Text of this khutbah that is hidden from the page but belongs to its
    /// archive entry (long bad sound, then recorded on).
    private var earlier: [TranslatedSegment] = []
    private var lastWords = Date.distantPast
    private var lastUpload = Date.distantPast
    /// The imam has begun (before that, the phone waits longer).
    private var heardWords = false
    private var watchTask: Task<Void, Never>?
    private let motion = MotionWatch()

    init() {
        // Still set: the last recording was never stopped.
        let d = UserDefaults.standard, since = d.double(forKey: Self.recordingKey)
        interruptedAt = Date(timeIntervalSince1970: since)
        interrupted = since > 0 && Date().timeIntervalSince1970 - since < 2 * 60 * 60
        d.removeObject(forKey: Self.recordingKey)
        Notices.shared.withdraw(.paused)   // a pause does not outlive the app
        for old in Journal.leftovers() {
            _ = ManuscriptStore.shared.keepWaiting(old.box, live: [])
            old.delete()
        }
        LateTranslation.shared.wake()
        checkDay()
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.writer?.lowMemory() }
        }
    }

    // MARK: Finding the session

    /// Called when the app opens: read along if a khutbah is live nearby.
    /// Never records by itself.
    func start() async {
        #if !STORE
        if LocalMode.shared.active { return }   // translated on this phone, without a server
        #endif
        guard status == .idle || status == .noSession else { return }
        if UserDefaults.standard.bool(forKey: "demoMode") { startDemo(); return }
        let config = ServerConfig.current()
        guard config.isConfigured else { problem = .noServer; return }
        if let fixed = config.fixedSessionID { connect(to: fixed); return }
        // The iOS question only ever comes after the explainer screen.
        guard LocationGate.shared.allowed else { return }
        if !(await look(create: false)) { keepLooking() }
    }

    /// Back in the app. After a while the phone may be in another mosque, or
    /// the khutbah it was connected to may be last week's.
    func foreground() async {
        if micDenied && AudioCapture.isAllowed { micDenied = false }
        checkDay()
        if interrupted, !wantsToHost, Date().timeIntervalSince(interruptedAt) > 2 * 60 * 60 { interrupted = false }
        LateTranslation.shared.wake()
        // The phone may be in a mosque now.
        if nearby != .khutbah && Date().timeIntervalSince(searchedAt) > 60 { nearby = .searching }
        guard !isDemo else { return }
        if Date().timeIntervalSince(finishedAt) > (finished?.manuscript == nil ? 1 : 12) * 60 * 60 { finished = nil }
        if wantsToHost { await checkStillThere(); return }
        if status == .idle || status == .noSession { await start(); return }
        guard !joinedByCode, ServerConfig.current().fixedSessionID == nil, LocationGate.shared.allowed,
              Date().timeIntervalSince(locatedAt) > 10 * 60 else { return }
        if !(await look(create: false)) { keepLooking() }
    }

    /// One search: position, then the khutbah there. True only if this search
    /// led to one (an older connection may still be open when it fails).
    private func look(create: Bool) async -> Bool {
        let config = ServerConfig.current()
        search += 1
        let mine = search
        /// Overtaken by a newer search: that one decides, nothing to repeat.
        func overtaken() -> Bool { mine != search }
        if client == nil { status = .locating }
        testRun?.note("look", ["step": "begin"])
        do {
            var here: CLLocation
            do { here = try await location.currentLocation() } catch LocationProvider.LocationError.unavailable {
                guard create, let known = lastHere, Date().timeIntervalSince(known.timestamp) < 10 * 60 else { throw LocationProvider.LocationError.unavailable }
                here = known
            }
            // Only whoever records is asked by itself (a wrong mosque would get
            // the text); the start screen has a button for it.
            if create, here.horizontalAccuracy > 200, location.isCoarse, !askedPrecise {
                askedPrecise = true
                await location.askForPrecise()
                here = try await location.currentLocation()
            }
            if overtaken() { return true }
            lastHere = here
            testRun?.note("look", ["step": "position", "meters": here.horizontalAccuracy])
            locationDenied = false
            // Too vague to tell mosques apart. Whoever records starts anyway:
            // better a khutbah of one's own than none.
            if here.horizontalAccuracy > 500 && !create {
                if client == nil { problem = .imprecise }
                if client == nil { status = .noSession; nearby = .unsure }
                return false
            }
            // Apple Maps is asked for the name only where this phone records.
            if create, placeName == nil || startedWhere == nil || here.distance(from: startedWhere!) > 150 {
                // The microphone already listens, so nothing is lost here.
                let p = await Self.namePlace(here)
                placeName = p?.name; placeIsMosque = p?.isMosque ?? false; placeCity = p?.city
            }
            testRun?.note("look", ["step": "name"])
            let lat = here.coordinate.latitude, lon = here.coordinate.longitude
            let res: LocateResult
            if create {
                res = try await Directory.locate(config, lat: lat, lon: lon, create: true, place: placeName, city: placeCity, isMosque: placeIsMosque)
            } else {
                // Whoever only reads keeps the exact position on the phone.
                res = try await Directory.find(config, lat: lat, lon: lon)
            }
            if overtaken() { return true }
            testRun?.note("look", ["step": "found", "session": res.session != nil])
            checkDay(res.open)
            stoppedByOwner = res.stopped == true
            if closed, wantsToHost { stopRecording(); problem = nil; status = .noSession; return false }
            // The name belongs to the khutbah recorded before, not to this one.
            if !create, let found = res.session, found != sessionID || placeName == nil { placeName = res.name; placeIsMosque = false; placeCity = res.city }
            if problem == .offline || problem == .noPosition || problem == .imprecise || problem == .server { problem = nil }
            guard let sid = res.session else {
                // A vague position must not take the running text away.
                if client != nil && isRunning && here.horizontalAccuracy > 65 { return true }
                // Nothing here (any more): let go of what was live elsewhere.
                if client != nil && !wantsToHost {
                    if following && hasManuscript { finish(reason: nil); following = false }
                    disconnect()
                }
                status = .noSession
                // A khutbah counts as here up to 150 m away: a vaguer or older position could miss it.
                let sure = client == nil && here.horizontalAccuracy <= 100 && Date().timeIntervalSince(here.timestamp) < 120
                nearby = sure ? .nothing : .unsure
                searchedAt = Date()
                return false
            }
            startedWhere = here
            locatedAt = Date()
            placed = true
            if sid == sessionID, let client {
                if wantsToHost { client.setCanHost(true) }
            } else {
                connect(to: sid)
            }
            return true
        } catch let e as LocationProvider.LocationError {
            testRun?.note("look", ["step": "noPosition"])
            if overtaken() { return true }
            locationDenied = e == .denied
            // No position indoors: the place found a while ago is the best guess.
            if create, PairedTV.isPaired, client != nil, await recordOwn() { return true }
            if create, let client, Date().timeIntervalSince(locatedAt) < 3 * 60 * 60 {
                placed = true
                client.setCanHost(true)
                return true
            }
            // Whoever reads along already needs no position.
            if e != .denied, create || client == nil { problem = .noPosition }
        } catch {
            if overtaken() { return true }
            testRun?.note("look", ["step": "failed", "error": (error as? URLError)?.code.rawValue ?? 0])
            problem = (error as? URLError)?.code == .badServerResponse ? .server : .offline
        }
        if client == nil { status = .noSession; nearby = .unsure }
        return false
    }

    /// Read along first, now this phone records: the name for the archive.
    private func nameRecordingPlace() {
        guard placeName == nil, let here = startedWhere else { return }
        let mine = search
        Task { [weak self] in
            let p = await Self.namePlace(here)
            guard let self, mine == self.search, self.placeName == nil else { return }
            self.placeName = p?.name
            self.placeIsMosque = p?.isMosque ?? false
            self.placeCity = p?.city
        }
    }

    /// The button under "too imprecise": iOS asks for the exact position.
    func allowPrecise() async {
        await location.askForPrecise()
        problem = nil
        if !(await look(create: false)) { keepLooking() }
    }

    /// While nothing is found, look again: now and then on the start screen,
    /// every few seconds while the microphone is already listening.
    private func keepLooking() {
        lookTask?.cancel()
        lookTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: self?.wantsToHost == true ? 4_000_000_000 : 15_000_000_000)
                guard let self, !Task.isCancelled, !self.isDemo,
                      self.client == nil || (self.wantsToHost && !self.placed) else { return }
                if await self.look(create: self.wantsToHost) { return }
            }
        }
    }

    private func connect(to sessionID: String) {
        if self.sessionID != sessionID {
            assembler.reset()
            earlier = []
            khutbahID = nil
            publish()
        }
        self.sessionID = sessionID
        nearby = .khutbah
        lookTask?.cancel()
        lastActive = Date()
        client?.disconnect()
        var cfg = ServerConfig.current()
        cfg.sessionID = sessionID
        let c = SessionClient(config: cfg)
        let box = levelBox
        c.levelProvider = { box.value }
        c.onMessage = { [weak self, weak c] msg in
            Task { @MainActor in
                guard let self, let c, c === self.client else { return }
                self.handle(msg)
            }
        }
        c.onConnectionChange = { [weak self, weak c] up in
            Task { @MainActor in
                guard let self, let c, c === self.client else { return }
                self.testRun?.note("line", ["up": up])
                self.isBackup = false
                if up {
                    if self.problem == .offline { self.problem = nil }
                } else if self.status != .idle {
                    self.status = .connecting
                    self.isRunning = false
                    self.connectionLost(c)
                }
            }
        }
        client = c
        status = .connecting
        if wantsToHost { c.setCanHost(true) }
        c.connect()
    }

    /// Says "no internet" only when the connection stays away for a moment.
    private func connectionLost(_ c: SessionClient) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, c === self.client, self.status == .connecting else { return }
            self.problem = .offline
        }
    }

    /// Reads along with the code the mosque shows on its TV (for people who
    /// do not share their location). False: no khutbah with this code.
    func join(code: String) async throws -> Bool {
        guard let sid = try await Directory.find(code: code, ServerConfig.current()) else { return false }
        leave()
        joinedByCode = true
        following = true
        finished = nil
        connect(to: sid)
        return true
    }

    // MARK: Start / stop (the only button)

    /// The microphone listens from the first moment and keeps everything
    /// until the server is found, so no word waits for the network.
    func startRecording() async {
        guard SpeechModel.canTranslate, !wantsToHost else { return }
        finished = nil
        problem = nil
        guard await AudioCapture.requestPermission() else {
            // Someone else's phone listens: just show the text.
            if isRunning { readAlong() } else { micDenied = true }
            return
        }
        guard !wantsToHost else { return }   // tapped twice
        micDenied = false
        let wasFollowing = following
        following = true
        wantsToHost = true
        placed = false
        reachedServer = false
        heardWords = false
        awaitsManuscript = false
        startedAt = Date()
        lastWords = Date()
        soundTooPoor = false
        soundUnclear = false
        // The next page first: starting the microphone holds everything up for a moment.
        try? await Task.sleep(for: .milliseconds(50))
        guard wantsToHost else { return }
        // The server may have made this phone the recording one meanwhile.
        guard pipe != nil || capture(uploading: false) else { wantsToHost = false; following = wasFollowing; return }
        interrupted = false
        mostListeners = 0
        hasPass = false
        starts += 1
        showLockCard(started: startedAt)
        UserDefaults.standard.set(startedAt.timeIntervalSince1970, forKey: Self.recordingKey)
        hideOldKhutbah()
        watch()
        if let fixed = ServerConfig.current().fixedSessionID {
            placed = true
            if let client { client.setCanHost(true) } else { connect(to: fixed) }
            return
        }
        // A paired phone records in a khutbah of its own: the TV shows only
        // that. Its own position decides where, not the khutbah it reads.
        let paired = PairedTV.isPaired && client != nil
        // So does a phone that is known here.
        let known = client != nil && startedWhere.map { !MosquePass.near(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude).isEmpty } == true
        if paired, joinedByCode || !LocationGate.shared.allowed, await recordOwn() { return }
        // Just opened: this is the place. Otherwise look where the phone is now.
        if !paired, !known, let client, joinedByCode || Date().timeIntervalSince(locatedAt) < 3 * 60 {
            placed = true
            client.setCanHost(true)
            if !joinedByCode { nameRecordingPlace() }
            return
        }
        lookTask?.cancel()
        if !(await look(create: true)) && wantsToHost { keepLooking() }
    }

    /// Without a position: the khutbah for the TV at the place of the one that
    /// is open. False: the server did not answer or knows no such place.
    private func recordOwn() async -> Bool {
        guard let sessionID else { return false }
        search += 1
        let mine = search
        let own = try? await Directory.own(ServerConfig.current(), near: sessionID).session
        guard mine == search, wantsToHost else { return true }
        guard let own else { return false }
        placed = true
        if own == self.sessionID, let client { client.setCanHost(true) } else { connect(to: own) }
        return true
    }

    /// The code from the TV was typed in. If this phone records already, the
    /// TV shows that khutbah, or this phone changes to one of its own.
    func pairWithTV(code: String) async throws -> Directory.PairResult {
        let recording = wantsToHost && !isDemo
        let result = try await Directory.pair(ServerConfig.current(), code: code, session: recording ? sessionID : nil)
        if case .paired(shown: false) = result, recording, wantsToHost { _ = await recordOwn() }
        return result
    }

    /// The khutbah from before (first Friday prayer) is not the one that
    /// begins now: empty page, and no archive entry for what nobody here heard.
    private func hideOldKhutbah() {
        guard wantsToHost, Date().timeIntervalSince(lastActive) > Self.newKhutbah else { return }
        earlier += assembler.segments
        assembler.reset()
        publish()
        if status == .live { status = .waiting }
    }

    /// The phone listens, but nothing has reached the server yet.
    var hasUnsentSound: Bool { wantsToHost && !writesItself && !reachedServer && Date().timeIntervalSince(startedAt) > 15 }

    /// This phone writes the khutbah itself and keeps every sentence.
    var writesItself: Bool {
        #if DEBUG
        if picturedWriting { return true }
        #endif
        return writer != nil
    }
    /// No internet, but everything is written down for later.
    var writesForLater: Bool { wantsToHost && writesItself && problem == .offline }

    /// Without the server nobody says who records: this phone writes for itself.
    /// If another one did, that is known as soon as the line is back.
    private func writeAlone() {
        guard wantsToHost, !micPaused, writer != nil, pipe != nil, writer?.active == false else { return }
        journals.last?.isCovered = false
        _ = capture(uploading: true)
    }

    /// Where the text of the running recording belongs in the archive.
    private func noteKhutbah(known: Bool = true) {
        guard wantsToHost, let journal = journals.last, journal.endedAt == nil else { return }
        journal.change {
            $0.archive = known && khutbahID != nil ? archiveID : nil
            $0.session = sessionID
            $0.khutbah = khutbahID
            $0.place = placeName
            $0.city = placeCity
        }
    }

    /// The recording is over: what has no translation yet waits in the archive.
    private func settle(_ journal: Journal, _ client: SessionClient?) {
        Task {
            // The last sentences may still be on their way.
            var left = 40
            while left > 0, journal.box.awaitsAnswer, client?.isUp == true { left -= 1; try? await Task.sleep(nanoseconds: 500_000_000) }
            journals.removeAll { $0 === journal }
            let live = journal.box.archive != nil && journal.box.archive == archiveID ? earlier + assembler.segments : []
            let id = ManuscriptStore.shared.keepWaiting(journal.box, live: live)
            journal.delete()
            guard let id else {
                if !wantsToHost { awaitsManuscript = false }   // too little to keep
                return
            }
            if awaitsManuscript, !wantsToHost {
                awaitsManuscript = false
                finished = Finished(manuscript: id, reason: finished?.reason, readers: mostListeners)
                finishedAt = Date()
            }
            LateTranslation.shared.wake()
        }
    }

    /// The start screen says where the khutbah is now and why it ended.
    private func finish(reason: AutoStop.Reason?) {
        let id = hasManuscript ? archiveID : nil
        finished = id == nil && reason == nil ? nil : Finished(manuscript: id, reason: reason, readers: mostListeners)
        finishedAt = Date()
    }

    /// A backup phone has nothing to pause: the text comes from another one.
    var canPause: Bool { wantsToHost && !isDemo && !isBackup && problem != .call }

    /// What was said so far is still translated. The phone stays connected and
    /// stays the recording one, so no other phone takes over meanwhile.
    func pause() {
        guard canPause, !paused else { return }
        steps?.note("pause", ["on": true])
        goOnAfterAll()
        paused = true
        levelBox.value = 0
        pipe?.pause()
    }

    func goOn() {
        guard paused else { return }
        steps?.note("pause", ["on": false])
        paused = false
        lastWords = Date()
        // A call came during the pause and is not over.
        if micPaused { microphoneTaken() }
    }

    /// Another reading language in the middle of the khutbah: the server sends
    /// everything so far in it, and nobody else notices.
    func changeLanguage() {
        guard !isDemo else { return }
        client?.setLanguage(Languages.currentTarget)
    }

    /// Back to the start screen; the microphone stays off.
    func dismissMicOff() { micDenied = false }

    /// Reads along without the microphone.
    func readAlong() {
        finished = nil
        mostListeners = listeners
        micDenied = false
        following = true
        saveManuscript()
    }

    /// Closes the text; a running recording ends first.
    func close() {
        if isDemo { endDemo(); return }
        if wantsToHost { stopRecording(); return }
        following = false
        finish(reason: nil)
        if joinedByCode { leave(); Task { await start() } }
    }

    /// The last words go to the server first; only then may another phone
    /// take over. The other way round the server would refuse them.
    func stopRecording(reason: AutoStop.Reason? = nil) {
        guard wantsToHost else { return }
        UserDefaults.standard.removeObject(forKey: Self.recordingKey)
        noteKhutbah(known: journals.last?.box.archive != nil)
        wantsToHost = false
        following = false
        archiveUntil = Date().addingTimeInterval(45)
        watchTask?.cancel(); watchTask = nil
        motion.stop()
        let client = client, writer = writer
        endCapture()
        micPaused = false
        if problem == .call { problem = nil }
        finish(reason: reason)
        awaitsManuscript = finished?.manuscript == nil
        let ended = startedAt
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            if let self, self.startedAt == ended, !self.wantsToHost { self.awaitsManuscript = false }
        }
        guard uploadsRunning > 0 else { client?.setCanHost(false); return }
        // Keeps running for a moment if the phone is locked right after Stop.
        let app = UIApplication.shared
        var background = UIBackgroundTaskIdentifier.invalid
        background = app.beginBackgroundTask { app.endBackgroundTask(background); background = .invalid }
        Task { [weak self] in
            // At most 8 s: offline, a waiting backup phone must take over.
            // While this phone still writes the last words, up to 20 s.
            var left = 80, more = 120
            while left > 0 {
                guard let self, self.uploadsRunning > 0 else { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
                if writer?.isBusy == true && more > 0 { more -= 1 } else { left -= 1 }
            }
            // Tapped Translate again meanwhile: stay the recording phone.
            if self?.wantsToHost != true { client?.setCanHost(false) }
            if background != .invalid { app.endBackgroundTask(background) }
        }
    }

    func dismissFinished() { finished = nil }

    private func disconnect() {
        client?.disconnect(); client = nil
        sessionID = nil
        khutbahID = nil
        isHost = false
        isRunning = false
        listeners = 0
        soundTooPoor = false
        soundUnclear = false
        assembler.reset()
        publish()
    }

    func leave() {
        search += 1
        micPaused = false
        placeName = nil
        placeCity = nil
        demoTask?.cancel(); demoTask = nil
        lookTask?.cancel(); lookTask = nil
        watchTask?.cancel(); watchTask = nil
        motion.stop()
        endCapture()
        wantsToHost = false
        disconnect()
        locatedAt = .distantPast
        problem = nil
        status = .idle
        nearby = .searching
        isDemo = false
        joinedByCode = false
    }

    func restart() async {
        // Settings were changed; a running recording goes on undisturbed.
        guard !wantsToHost else { return }
        if joinedByCode, let sessionID, !UserDefaults.standard.bool(forKey: "demoMode") { connect(to: sessionID); return }
        leave()
        await start()
    }

    // MARK: The recording ends by itself (AutoStop)

    private func watch() {
        watchTask?.cancel()
        motion.start()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.stillListening()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let self, !Task.isCancelled, self.wantsToHost else { return }
                // Silence only counts while text could arrive.
                if self.status == .connecting || self.client == nil || !self.placed || self.micPaused || self.paused
                    || self.problem != nil || self.onPhone == .hot || self.onPhone == .failing || (self.soundTooPoor && !self.isHost) { self.lastWords = Date() }
                // No position and no internet look alike in a basement.
                if !self.reachedServer, Date().timeIntervalSince(self.startedAt) > 30 { self.writeAlone() }
                // Poor sound brings no text; pieces of speech still go out.
                if self.soundTooPoor { self.lastWords = max(self.lastWords, self.lastUpload) }
                self.endIfOver(moved: nil)
                await self.renewPass()
            }
        }
    }

    /// Once in a khutbah, after ten minutes of speech (the server counts them).
    private func renewPass() async {
        guard isHost, !hasPass, Date().timeIntervalSince(startedAt) > 11 * 60, Date().timeIntervalSince(passAsked) > 60,
              let sessionID, let here = startedWhere else { return }
        passAsked = Date()
        hasPass = await Directory.renewPass(ServerConfig.current(), session: sessionID, lat: here.coordinate.latitude, lon: here.coordinate.longitude)
    }

    /// As long as sound comes in, the notification that the translation has
    /// stopped is put off. A backup phone may fall silent: another one records.
    private func stillListening() {
        guard wantsToHost, !micPaused, let audio else { return }
        if isHost || !reachedServer {
            guard audio.hears else { return }
            Notices.shared.warnOfStop(in: 90)
        } else {
            Notices.shared.withdraw(.stopped)
        }
        LockCard.shared.update(problem)
    }

    /// New text: does the prayer begin? A backup phone ends too, or it would
    /// take over and record the prayer.
    private func lookForPrayer() {
        guard wantsToHost, !isDemo, !paused else { return }
        let sign = PrayerStart.sign(in: (assembler.segments.suffix(8).map(\.arabic) + [pendingArabic]).joined(separator: " "))
        switch sign {
        case .iqama, .words:
            guard endsAt == nil, Date().timeIntervalSince(startedAt) > PrayerStart.earliest,
                  Date().timeIntervalSince(saidNo) > PrayerStart.rest else { return }
            steps?.note("prayer", ["iqama": sign == .iqama])
            countDown()
        case .spokenOn:
            if endsAt != nil { steps?.note("prayer", ["spokenOn": true]); endsAt = nil }
        case nil: break
        }
    }

    private func countDown() {
        endsAt = Date().addingTimeInterval(PrayerStart.countdown)
        endTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(PrayerStart.countdown * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stopRecording(reason: .prayer)
        }
    }

    /// "No, go on", in the app or on the lock screen.
    func goOnAfterAll() {
        guard endsAt != nil else { return }
        steps?.note("prayer", ["no": true])
        saidNo = Date()
        endsAt = nil
    }

    /// The card on the lock screen has the buttons of the app.
    private func showLockCard(started: Date) {
        let card = LockCard.shared
        card.mayPause = { [weak self] in self?.canPause == true }
        card.act = { [weak self] act in
            guard let self, self.wantsToHost else { return }
            switch act {
            case .pause: self.pause()
            case .goOn: self.goOn()
            case .end: self.stopRecording()
            case .stay: self.goOnAfterAll()
            case .ask: break   // the card itself
            }
        }
        card.begin(started: started, problem: problem)
    }

    private func endIfOver(moved: Double?) {
        let now = Date()
        if let why = AutoStop.reason(recordedFor: now.timeIntervalSince(startedAt),
                                     silentFor: now.timeIntervalSince(lastWords), heardWords: heardWords,
                                     movedMeters: moved, walkedAway: motion.walkedAway) {
            stopRecording(reason: why)
        }
    }

    /// The app is opened again while it records: still in the mosque?
    private func checkStillThere() async {
        guard let from = startedWhere, !joinedByCode, LocationGate.shared.allowed,
              Date().timeIntervalSince(startedAt) > 5 * 60,
              let here = try? await location.currentLocation(), here.horizontalAccuracy <= 100, wantsToHost else { return }
        // Indoors both positions can be far off: only what is left counts.
        endIfOver(moved: here.distance(from: from) - max(from.horizontalAccuracy, 0) - here.horizontalAccuracy)
    }

    // MARK: Messages from the server

    private func handle(_ msg: ServerMessage) {
        switch msg {
        case .role(let host, let gap):
            steps?.note("role", ["host": host])
            isHost = host
            let asked = client?.wantsToHost == true
            if wantsToHost && asked { reachedServer = true }
            isBackup = wantsToHost && asked && !host
            if isBackup, isRunning { journals.last?.isCovered = true }
            if host && wantsToHost { journals.last?.isCovered = false }
            if host && wantsToHost { _ = capture(uploading: true, gap: gap) }
            else if host { client?.setCanHost(false) }
            else if wantsToHost { _ = capture(uploading: false, found: asked) }   // backup phone
            else { endCapture() }
            if status == .connecting { status = items.isEmpty ? .waiting : .live }
        case .backlog(let segs, let pending, let khutbah, let idle):
            khutbahID = khutbah
            lastActive = Date().addingTimeInterval(-idle)
            let old = wantsToHost && idle > Self.newKhutbah
            earlier = old ? segs : []
            assembler.replaceAll(with: old ? [] : segs, pending: old ? "" : pending)
            publish()
            noteKhutbah(known: !old)
            for j in journals { j.change { $0.translated(except: pending) } }
            saveManuscript()
            status = items.isEmpty && pending.isEmpty ? .waiting : .live
        case .segments(let segs):
            lastWords = Date()
            lastActive = Date()
            heardWords = true
            assembler.ingest(segs)
            early.answered()
            publish()
            steps?.note("shown", ["sentences": segs.map(\.english), "arabic": segs.map(\.arabic)])
            saveManuscript()
            status = .live
            if problem == .server || problem == .offline || problem == .limit { problem = nil }
        case .pending(let text):
            steps?.note("arabic", ["text": text])
            assembler.setPending(text)
            for j in journals { j.change { $0.translated(except: text) } }
            early.answered()
            showWaiting()
            if !text.isEmpty { status = .live; lastWords = Date(); lastActive = Date(); heardWords = true }
        case .listeners(let n, let live):
            listeners = n
            mostListeners = max(mostListeners, n)
            isRunning = live
            // The other phone wrote the same khutbah; its text is here now.
            if live, isBackup, wantsToHost { journals.last?.isCovered = true }
            if micDenied && live { readAlong() }
        case .sound(let ok, let unclear):
            steps?.note("sound", ["ok": ok, "unclear": unclear])
            soundTooPoor = !ok
            soundUnclear = ok && unclear
        case .limit:
            problem = .limit
        case .closed(let stopped):
            checkDay(false)
            stoppedByOwner = stopped
            stopRecording()
        case .removed:
            journals.forEach { $0.change { $0.clear() } }
            letGo()
            problem = .removed
        case .timeUp:
            stopRecording(reason: .tooLong)
        case .reset(let khutbah):
            khutbahID = khutbah
            lastActive = Date()
            soundTooPoor = false
            soundUnclear = false
            earlier = []
            assembler.reset()
            publish()
            noteKhutbah()
            status = .waiting
        case .elsewhere:
            guard wantsToHost, ServerConfig.current().fixedSessionID == nil, LocationGate.shared.allowed else { return }
            joinedByCode = false
            disconnect()
            placed = false
            Task { if !(await look(create: true)) && wantsToHost { keepLooking() } }
        case .gone:
            guard ServerConfig.current().fixedSessionID == nil, !joinedByCode, !wantsToHost else { return }
            disconnect()
            status = .idle
            nearby = .searching
            Task { await start() }
        }
    }

    /// Reported and hidden: the app no longer opens it by itself.
    func hide() {
        guard let sessionID else { return }
        HiddenKhutbahs.add(sessionID)
        letGo()
    }

    /// Away from this khutbah; what was read stays in the archive.
    private func letGo() {
        if wantsToHost { stopRecording() }
        search += 1   // a search still running must not lead back
        following = false
        joinedByCode = false
        placeName = nil
        placeCity = nil
        disconnect()
        status = .noSession
        nearby = .searching
        if LocationGate.shared.allowed { keepLooking() }
    }

    enum ScreenError: Error { case noPosition, noServer }

    /// Address for the TV in this mosque. It stays the same every week and
    /// can be set up on any day, also when no khutbah is running.
    func screenAddress() async throws -> URL {
        let config = ServerConfig.current()
        guard let base = config.baseURL else { throw ScreenError.noServer }
        // While a khutbah runs the server already knows the place: nothing to
        // measure, which takes long or fails inside a mosque.
        if following || wantsToHost, let sessionID,
           let code = try? await Directory.screenCode(config, place: ["session": sessionID]) {
            return base.appendingPathComponent("tv/\(code)")
        }
        let place: [String: Any]
        if joinedByCode || !LocationGate.shared.allowed {
            // The server knows the place of the khutbah that is open.
            guard let sessionID else { throw ScreenError.noPosition }
            place = ["session": sessionID]
        } else {
            guard let here = try? await location.currentLocation(), here.horizontalAccuracy <= 100 else { throw ScreenError.noPosition }
            place = ["lat": here.coordinate.latitude, "lon": here.coordinate.longitude, "acc": here.horizontalAccuracy]
        }
        do {
            let code = try await Directory.screenCode(config, place: place)
            return base.appendingPathComponent("tv/\(code)")
        } catch { throw ScreenError.noServer }
    }

    /// Links to share the live khutbah: browser reading (works on Android)
    /// and the big-screen view for a TV in the mosque.
    var shareLinks: (reader: URL, tv: URL, code: String)? {
        guard let sessionID, let base = ServerConfig.current().baseURL else { return nil }
        let code = String(sessionID.replacingOccurrences(of: "-", with: "").prefix(6)).uppercased()
        return (base.appendingPathComponent("j/\(code)"), base.appendingPathComponent("tv/\(code)"), code)
    }

    // MARK: Archive

    /// Every khutbah has its own entry, also a second one at the same place.
    private var archiveID: String? {
        guard let sessionID else { return nil }
        return khutbahID.map { "\(sessionID)-\($0)" } ?? sessionID
    }

    /// For a report.
    var lastSentences: [String] { assembler.segments.suffix(6).map(\.english) }

    private var hasManuscript: Bool { archiveID.flatMap { ManuscriptStore.shared.manuscript($0) } != nil }

    /// Every khutbah followed is kept in the archive (updated as it grows).
    private func saveManuscript() {
        guard !isDemo, following || Date() < archiveUntil, let sessionID, let id = archiveID else { return }
        if !assembler.segments.isEmpty { noteKhutbah() }
        // Before the server has said which khutbah this is, it would get an entry of its own.
        guard khutbahID != nil || ServerConfig.current().fixedSessionID != nil, !assembler.segments.isEmpty else { return }
        ManuscriptStore.shared.record(id: id, session: sessionID, khutbah: khutbahID, place: placeName, city: placeCity, segments: earlier + assembler.segments)
        if awaitsManuscript, !wantsToHost, hasManuscript {
            awaitsManuscript = false
            finish(reason: finished?.reason)
        }
    }

    struct Place: Sendable { let name: String; let isMosque: Bool; var city: String? }

    /// Name of the mosque at this position (Apple Maps), else the street.
    /// The street is only shown on this phone, never sent.
    static func namePlace(_ loc: CLLocation) async -> Place? {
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
            if let near, let name = near.0.name { return Place(name: name, isMosque: true, city: near.0.placemark.locality) }
        }
        if let pm = try? await CLGeocoder().reverseGeocodeLocation(loc).first {
            return Place(name: [pm.thoroughfare, pm.locality].compactMap { $0 }.joined(separator: ", "), isMosque: false)
        }
        return nil
    }

    private func publish() {
        blocks = assembler.blocks   // first: the screen is drawn when `items` changes
        items = assembler.items
        showWaiting()
    }

    /// The grey line: words that are not translated yet.
    private var early = EarlyText()
    private func showWaiting() {
        early.server(holds: assembler.pending)
        if pendingArabic != early.line { pendingArabic = early.line }
        lookForPrayer()
    }

    // MARK: Audio capture (host uploads; a backup phone only keeps the last 45 s)

    /// Starts the microphone if needed and sets whether chunks are uploaded.
    /// When this phone becomes the recording one, what the server is missing
    /// (`gap` seconds) goes out first, so nothing is lost in the switch.
    private func capture(uploading: Bool, gap: Double? = nil, found: Bool = false) -> Bool {
        if let pipe {
            if found { pipe.serverFound() }
            pipe.setUploading(uploading, gap: gap)
            writer?.active = uploading
            markTestStart(uploading)
            return true
        }
        let (stream, cont) = AsyncStream<TimedChunk>.makeStream(bufferingPolicy: .unbounded)
        let box = levelBox
        let run: TestRun? = TestRun.enabled ? TestRun() : nil
        let pipe = ChunkPipe(onChunk: {
                                 run?.note("cut", ["sec": Double($0.count) / 16_000, "db": TestRun.decibels($0), "age": Date().timeIntervalSince($1)])
                                 cont.yield(TimedChunk(samples: $0, at: $1))
                             },
                             onPaused: { cont.yield(TimedChunk(samples: [], at: Date(), handOver: true)) },
                             onLevel: { box.value = $0 },
                             onEnd: { cont.finish() })
        let capture = AudioCapture()
        let gate = gate
        capture.onSamples = { samples in
            guard !gate.isShut else { return }
            pipe.feed(samples)
            run?.sound(samples)
        }
        capture.onPause = { [weak self] in MainActor.assumeIsolated { self?.microphoneTaken() } }
        capture.onResume = { [weak self] in MainActor.assumeIsolated { self?.microphoneBack() } }
        #if DEBUG
        capture.testInput = AppTest.input
        #endif
        do {
            try capture.start()
        } catch {
            run?.finish()
            problem = .micFailed
            return false
        }
        audio = capture
        self.pipe = pipe
        pipe.setUploading(uploading, gap: gap)
        testRun = run
        steps = run
        run?.note("start", ["version": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "", "iOS": UIDevice.current.systemVersion,
                            "uploading": uploading, "language": Languages.currentTarget])
        testMarked = false
        if run != nil, let code = shareLinks?.code { testCode = code }
        markTestStart(uploading)
        let phone = startWriter(stream, uploading: uploading)
        let journal = phone?.journal
        // Decided once for this recording, whatever is chosen meanwhile.
        let maySendSound = SpeechModel.sendsSound

        // Uploads strictly one after another, so the text stays in order.
        // The connection is kept here too, so the last chunk still goes out
        // when the person leaves the khutbah. After "Stop" and "Translate"
        // the chunks of the first recording go out before the new ones.
        let previous = uploader
        uploadsRunning += 1
        uploader = Task { [weak self] in
            defer { self?.uploadsRunning -= 1 }
            await previous?.value
            var known: SessionClient?
            for await chunk in phone?.pieces ?? stream {
                if known == nil { known = self?.client }
                // Its words stay grey until the server's answer. (After Stop and
                // Translate the line belongs to the new recording.)
                let shown = phone != nil && phone === self?.writer && !chunk.handOver
                if shown { self?.early.sends() }
                defer { if shown, phone === self?.writer { self?.early.answered(); self?.showWaiting() } }
                // Written without the server: it waits until one is found.
                while known == nil, chunk.said != nil, journal?.endedAt == nil {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    known = self?.client
                }
                guard let client = known else { continue }   // after Stop the journal has it
                if chunk.handOver {
                    // Everything heard before the call is at the server: now a
                    // backup phone may record (unless the call is over already).
                    if self?.micPaused == true { client.setCanHost(false) }
                    continue
                }
                var trace: String?
                if let run {
                    run.note("written", ["sec": chunk.seconds, "writeMs": chunk.writeMs ?? 0, "sure": chunk.sure.flatMap { $0.isFinite ? Double($0) : nil } ?? 0,
                                         "poor": chunk.said?.poor ?? false, "text": chunk.said?.text ?? "", "verses": chunk.said?.verses.joined(separator: " ") ?? ""])
                    trace = run.header(chunk: chunk.samples, queuedMs: Int(Date().timeIntervalSince(chunk.at) * 1000), writeMs: chunk.writeMs, sure: chunk.sure)
                    if let code = self?.shareLinks?.code { self?.testCode = code }
                }
                var said = chunk.said
                // Sound of a language the phone writes itself never leaves it.
                if said == nil, !maySendSound { continue }
                var unsure = chunk.unsure
                if unsure, !UploadPolicy.maySendUnsure(lastFailure: phone?.soundFailed, now: Date()) {
                    unsure = false
                    said = .init(text: "", poor: true)
                }
                var wav = said == nil ? WAVEncoder.encode(chunk.samples) : Data()
                let id = chunk.id
                let first = Date()
                var attempt = 0, refused = 0
                sending: while true {
                    attempt += 1
                    let sent = Date()
                    let result: SessionClient.UploadResult
                    if let said {
                        result = await client.sendText(said, seconds: chunk.seconds, chunkID: id, spokenAt: chunk.at, trace: trace)
                    } else {
                        result = await client.upload(wav: wav, chunkID: id, spokenAt: chunk.at, trace: trace,
                                                     within: unsure ? UploadPolicy.unsureSeconds : nil)
                    }
                    run?.uploaded(roundTripMs: Int(Date().timeIntervalSince(sent) * 1000))
                    run?.note("sent", ["ms": Int(Date().timeIntervalSince(sent) * 1000), "answer": "\(result)", "attempt": attempt])
                    if unsure, case .failed(let why) = result, why != .limitReached {
                        // Same id: the server counts it once, whatever arrived.
                        phone?.soundFailed = Date()
                        unsure = false
                        said = .init(text: "", poor: true)
                        continue sending
                    }
                    switch result {
                    case .ok:
                        self?.uploadWorked()
                        if let journal { self?.delivered(id, journal, client) }
                        break sending
                    case .notHost:
                        // Refused although no other phone took over: the server
                        // has not seen this phone come back yet. Keep the words.
                        if let self, self.wantsToHost, journal?.endedAt == nil, self.isHost || self.status == .connecting, refused < 30 {
                            refused += 1
                            try? await Task.sleep(nanoseconds: 1_000_000_000)
                            continue sending
                        }
                        if journal == nil { self?.pipe?.setUploading(false, gap: nil) }
                        else if journal?.endedAt == nil { self?.stepBack() }
                        break sending
                    case .failed(.status(404)) where said != nil && phone?.maySendSound == true:
                        // An old server that takes no texts: the sound, as before.
                        phone?.giveUp()
                        said = nil
                        wav = WAVEncoder.encode(chunk.samples)
                        continue sending
                    case .failed(let answer):
                        // An old server and no sound allowed: the notice says that the
                        // phone keeps trying, so it does (as when the server fails).
                        let failure: UploadPolicy.Failure = said != nil && answer == .status(404) ? .status(503) : answer
                        if journal?.endedAt == nil { self?.uploadFailed(failure) }
                        if said != nil, let journal {
                            // The text is safe in its file. While it is recorded it waits for
                            // the internet as long as it takes; after Stop only for a moment.
                            if let ended = journal.endedAt, !client.isUp || Date().timeIntervalSince(ended) > 8 { break sending }
                            if failure == .network || failure == .status(429) {
                                try? await Task.sleep(nanoseconds: UInt64(min(attempt, 3)) * 1_000_000_000)
                                continue sending
                            }
                            if case .status(let code) = failure, (400..<500).contains(code) { journal.change { $0.drop(id) } }
                        }
                        guard let wait = UploadPolicy.retryDelay(after: failure, attempt: attempt,
                                                                 age: Date().timeIntervalSince(first)) else { break sending }
                        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    }
                }
            }
            if let journal { self?.settle(journal, known) }
        }
        return true
    }

    /// The server has this piece. Its translation usually came just before the answer.
    private func delivered(_ id: String, _ journal: Journal, _ client: SessionClient) {
        journal.change { $0.sent(id) }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard client === self.client, client.isUp, status != .connecting else { return }
            journal.change { $0.translated(except: assembler.pending) }
        }
    }

    /// Another phone records: this one stops writing.
    private func stepBack() {
        pipe?.setUploading(false, gap: nil)
        writer?.active = false
    }

    // MARK: The phone writes the text itself (SpeechPackage)

    /// nil when the option is off or cannot work now: then everything below is
    /// as if it did not exist.
    private func startWriter(_ sound: AsyncStream<TimedChunk>, uploading: Bool) -> PhoneWriter? {
        SpeechModel.setRecording(true)
        guard let speech = SpeechModel.writing else {   // another language: the sound goes to the server
            writer = nil
            onPhone = .off
            return nil
        }
        let w = PhoneWriter(speech, maySendSound: SpeechModel.sendsTestSound)
        let journal = Journal(source: speech.language, language: Languages.currentTarget)
        w.journal = journal
        journals.append(journal)
        w.isPatient = { [weak self] in self.map { $0.problem == .offline || $0.client?.isUp != true } ?? true }
        writer = w
        // After a long silence it is another khutbah than the one on the screen.
        noteKhutbah(known: Date().timeIntervalSince(lastActive) <= Self.newKhutbah)
        w.secondEar = SecondEar(for: speech, run: testRun)
        onPhone = .writing
        w.onTrouble = { [weak self, weak w] trouble in
            guard let self, let w, w === self.writer else { return }
            self.phoneTrouble(trouble, maySendSound: w.maySendSound)
        }
        // The app died in the middle of the last khutbah, perhaps because of
        // this. The server helps out, so it does not happen again and again.
        if interrupted && w.maySendSound { w.giveUp() }
        early.stopped()
        #if !STORE   // first on our own phones: does it make them too warm?
        w.onEarly = { [weak self, weak w] text in
            guard let self, let w, w === self.writer else { return }
            if !text.isEmpty { self.testRun?.note("early", ["text": text]) }
            self.early.heard(text)
            self.showWaiting()
        }
        w.onNoEarly = { [weak self] why in self?.testRun?.note("noEarly", ["why": why, "thermal": ProcessInfo.processInfo.thermalState.rawValue]) }
        #if !STORE
        w.onCleaned = { [weak self] seconds, took in self?.testRun?.note("cleaned", ["sec": seconds, "took": took, "not": SoundCleaning.shared.why ?? "", "thermal": ProcessInfo.processInfo.thermalState.rawValue]) }
        #endif
        w.onEarlyTook = { [weak self] seconds, took in self?.testRun?.note("earlyWork", ["sec": seconds, "took": took, "thermal": ProcessInfo.processInfo.thermalState.rawValue]) }
        w.onWritten = { [weak self, weak w] text in
            guard let self, let w, w === self.writer else { return }
            self.early.wrote(text)
            self.showWaiting()
        }
        pipe?.listenEarly { [weak w] sound, piece in Task { @MainActor in w?.early(sound, piece: piece) } }
        #endif
        w.run(sound)
        w.active = uploading
        return w
    }

    private func phoneTrouble(_ trouble: LocalSpeechPolicy.Trouble?, maySendSound: Bool) {
        testRun?.note("phone", ["trouble": trouble.map { "\($0)" } ?? "none"])
        guard let trouble else {
            guard maySendSound, onPhone == .sending else { onPhone = .writing; return }
            onPhone = .back
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                if self?.onPhone == .back { self?.onPhone = .writing }
            }
            return
        }
        if maySendSound { onPhone = .sending; return }
        switch trouble {
        case .heat: onPhone = .hot
        case .slow: onPhone = .slow
        case .error: onPhone = .failing
        }
    }

    private func uploadWorked() {
        lastUpload = Date()
        if problem == .offline || problem == .server || problem == .limit { problem = nil }
    }

    private func uploadFailed(_ f: UploadPolicy.Failure) {
        guard wantsToHost, problem != .call else { return }
        switch f {
        case .network: problem = .offline
        case .limitReached: problem = .limit
        case .over: break   // the notice says so and stops the recording
        case .status: problem = .server
        }
    }

    /// A call took the microphone. What was heard so far goes out, then a
    /// backup phone in the mosque takes over if there is one.
    private func microphoneTaken() {
        guard wantsToHost, let pipe else { return }
        micPaused = true
        // Nothing is missed in a pause; goOn() looks again.
        if paused { return }
        // Siri or an alarm is over sooner.
        if isHost || !reachedServer { Notices.shared.warnOfStop(in: 8) }
        levelBox.value = 0
        problem = .call
        pipe.pause()
        let app = UIApplication.shared
        endPausedTask()
        pausedTask = app.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.endPausedTask() } }
    }

    private func microphoneBack() {
        guard micPaused else { return }
        micPaused = false
        if problem == .call { problem = nil }
        endPausedTask()
        Notices.shared.withdraw(.stopped)
        stillListening()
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
        if writer != nil { journals.last?.endedAt = Date() }
        audio.stop()
        Notices.shared.withdraw(.stopped)
        self.audio = nil
        writer = nil   // goes on by itself until its last piece is written
        early.stopped()
        showWaiting()
        onPhone = .off
        SpeechModel.setRecording(false)
        pipe?.finish()
        pipe = nil
        let run = testRun
        testRun = nil
        if let run, let client { Task { await client.testMark("stop", trace: run.header(chunk: [], queuedMs: 0)) } }
        // Let the last chunk reach the file before it is closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { run?.finish() }
        levelBox.value = 0
    }

    var exportText: String { assembler.exportText() }

    // MARK: Demo mode (no server needed; used for screenshots and App Review)

    private func startDemo() {
        isDemo = true
        status = .waiting
        demoTask = Task { [weak self] in
            for (arabic, response) in DemoScript.responses {
                try? await Task.sleep(nanoseconds: 2_600_000_000)
                guard let self, !Task.isCancelled else { return }
                self.assembler.setPending(arabic)
                self.pendingArabic = arabic
                self.status = .live
                try? await Task.sleep(nanoseconds: 600_000_000)
                guard !Task.isCancelled else { return }
                self.assembler.setPending("")
                self.assembler.ingest(response.segments)
                self.publish()
            }
        }
    }

    /// Closing the sample khutbah also turns demo mode off.
    private func endDemo() {
        UserDefaults.standard.set(false, forKey: "demoMode")
        leave()
        Task { await start() }
    }

    /// Fills the screen at once; used by the screenshot job.
    func loadDemoInstantly() {
        leave()
        for (_, response) in DemoScript.responses { assembler.ingest(response.segments) }
        publish()
        pendingArabic = "واعلموا رحمكم الله أن"
        status = .live
        isHost = true
        wantsToHost = true
        following = true
        listeners = 37
    }

    #if DEBUG
    /// Screenshots of states that are hard to bring about in the simulator.
    func show(state: String) {
        leave()
        lookTask?.cancel()
        switch state {
        case "searching": nearby = .searching
        case "unsure": nearby = .unsure
        case "running": nearby = .khutbah
        default: nearby = .nothing
        }
        func text() { for (_, r) in DemoScript.responses { assembler.ingest(r.segments) }; publish(); status = .live }
        switch state {
        case "waiting": following = true; wantsToHost = true; status = .waiting
        case "offline": text(); following = true; wantsToHost = true; status = .connecting; problem = .offline
        case "offlineWriting":
            text(); following = true; wantsToHost = true; status = .connecting
            picturedWriting = true; LockCard.shared.writes = true
            problem = .offline
        case "savedWaiting":
            text()
            var box = Outbox(started: Date().addingTimeInterval(-43 * 60), source: "ar", language: Languages.currentTarget)
            box.place = "Masjid Al-Iman"; box.city = "Berlin"
            for (i, r) in DemoScript.responses.enumerated() {
                box.add(WrittenPiece(id: "\(i)", text: r.0, seconds: 20, at: Date().addingTimeInterval(Double(i - 5) * 60)))
            }
            following = false; status = .noSession
            if let id = ManuscriptStore.shared.keepWaiting(box, live: []) { finished = Finished(manuscript: id, reason: nil) }
        case "sound": text(); following = true; wantsToHost = true; soundTooPoor = true
        case "unclear": text(); following = true; wantsToHost = true; soundUnclear = true
        case "call": text(); following = true; wantsToHost = true; problem = .call
        case "mic": following = false; micDenied = true
        case "searching", "unsure": following = false; status = .noSession
        case "paused": following = false; status = .noSession; closed = true; stoppedByOwner = true
        case "removed": following = false; status = .noSession; problem = .removed
        case "finished": following = false; status = .noSession; finished = Finished(manuscript: nil, reason: .silence)
        case "interrupted": following = false; status = .noSession; interrupted = true
        case "reading": text(); following = true; wantsToHost = true; isRunning = true; listeners = 38
        case "sending", "back", "hot", "slow", "failing":
            text(); following = true; wantsToHost = true; isHost = true; isRunning = true; listeners = 38
            switch state {
            case "sending": onPhone = .sending
            case "back": onPhone = .back
            case "hot": onPhone = .hot
            case "slow": onPhone = .slow
            default: onPhone = .failing
            }
        case "ending": text(); following = true; wantsToHost = true; isRunning = true; listeners = 38; countDown()
        case "quiet": text(); following = true; wantsToHost = true; isRunning = true; listeners = 38; starts += 1
        case "saved", "savedWriting", "savedOffline", "savedShort":
            text()
            let de = Languages.currentTarget == "de"
            let segments = state == "savedShort" ? Array(assembler.segments.prefix(2)) : assembler.segments + assembler.segments
            let summary = KhutbaSummary(title: de ? "Diese Welt ist nur ein Durchgang" : "This world is only a passage",
                summary: de ? "Der Imam rief dazu auf, Allah in jeder Lage zu fürchten. Diese Welt vergeht, das Jenseits bleibt."
                            : "The imam called on everyone to fear Allah in every state. This world passes, the Hereafter stays.",
                keyPoints: de ? ["Beginne alles mit dem Lob Allahs", "Fürchte Allah, auch wenn dich niemand sieht", "Nimm aus dieser Welt Gutes für das Jenseits mit"]
                              : ["Begin everything with the praise of Allah", "Fear Allah even when nobody sees you", "Take good from this world into the Hereafter"])
            following = false; status = .noSession
            ManuscriptStore.shared.show(Manuscript(id: "picture", date: Date().addingTimeInterval(-43 * 60), updated: Date(),
                                                   place: "Panoramastraße, Berlin", segments: segments,
                                                   summary: state == "saved" ? summary : nil,
                                                   summarizedCount: segments.count, lang: Languages.currentTarget), state: state)
            finished = Finished(manuscript: "picture", reason: nil, readers: state == "savedShort" ? 1 : 38)
        case "archive":
            text()
            let lang = Languages.currentTarget
            let titles = ["de": ["Diese Welt ist nur ein Durchgang", "Geduld in schweren Zeiten", "Die Rechte der Nachbarn"],
                          "tr": ["Bu dünya bir geçittir", "Zor zamanlarda sabır", "Komşu hakları"],
                          "pl": ["Ten świat to tylko przejście", "Cierpliwość w trudnych czasach", "Prawa sąsiadów"]][lang]
                ?? ["This world is only a passage", "Patience in hard times", "The rights of neighbours"]
            // The last Fridays, as in a real archive.
            let friday = Calendar(identifier: .gregorian).nextDate(after: Date(), matching: DateComponents(hour: 13, weekday: 6),
                                                                   matchingPolicy: .nextTime, direction: .backward) ?? Date()
            let count = UserDefaults.standard.integer(forKey: "archiveCount")
            for i in 0..<(count > 0 ? count : titles.count) {
                let title = titles[i % titles.count]
                let day = friday.addingTimeInterval(-Double(i) * 7 * 86_400)
                ManuscriptStore.shared.save(Manuscript(id: "picture-\(i)", session: "picture", date: day, updated: day, place: "Masjid Al-Iman", city: "Berlin",
                                                       segments: assembler.segments, summary: KhutbaSummary(title: title, summary: lang == "de" ? "Der Imam erinnert daran, dass diese Welt nur ein Weg ist und jede gute Tat bleibt." : "The imam reminds us that this world is only a path and every good deed remains.",
                                                                                                                     keyPoints: []),
                                                       summarizedCount: assembler.segments.count, lang: lang))
            }
            following = false; status = .noSession
        case "running": following = false; status = .live; isRunning = true
        case "stream":   // goes on for minutes, for the tests of scrolling back
            following = true; wantsToHost = true; isRunning = true; status = .live
            Task {
                for n in 1...90 {
                    // Words that wait make the list taller first, as in a mosque.
                    pendingArabic = "واعلموا رحمكم الله"
                    if n > 12 { try? await Task.sleep(for: .seconds(1)) }
                    pendingArabic += " أن هذه الدنيا دار ممر لا دار مقر"
                    if n > 12 { try? await Task.sleep(for: .seconds(1)) }
                    assembler.ingest([TranslatedSegment(arabic: "الجملة رقم \(n)", english: "Satz \(n): Jeder Tag, der vergeht, bringt uns der Begegnung mit Allah näher.", isQuran: false)])
                    publish()
                }
            }
        case "blocks":   // one after the other, to see where the page stops
            text(); following = true; wantsToHost = true; isRunning = true; listeners = 38
            Task {
                for block in DemoScript.blocks {
                    try? await Task.sleep(for: .seconds(1))
                    assembler.ingest(block)
                    publish()
                }
            }
        default: break
        }
        if UserDefaults.standard.bool(forKey: "lockCard") {
            showLockCard(started: Date().addingTimeInterval(-23 * 60))
        }
    }
    #endif
}

/// The phone's raw motion while it records, to notice that it is carried
/// home. iOS needs no permission for this and nothing leaves the phone.
final class MotionWatch: @unchecked Sendable {
    private let manager = CMMotionManager()
    private let queue: OperationQueue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 1; return q }()
    private let lock = NSLock()
    private var walked = false

    var walkedAway: Bool { lock.lock(); defer { lock.unlock() }; return walked }

    func start() {
        stop()
        guard manager.isAccelerometerAvailable else { return }
        manager.accelerometerUpdateInterval = 0.1
        var detector = WalkDetector(samplesPerSecond: 10)
        manager.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let self, let a = data?.acceleration else { return }
            if detector.add((a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()) {
                self.lock.lock(); self.walked = true; self.lock.unlock()
            }
        }
    }

    func stop() {
        manager.stopAccelerometerUpdates()
        lock.lock(); walked = false; lock.unlock()
    }
}

/// One chunk of speech and when its last word was spoken.
struct TimedChunk: Sendable {
    /// Stays the same when it is sent again.
    let id = UUID().uuidString.lowercased()
    private(set) var samples: [Float]
    let at: Date
    /// No sound: the microphone is gone, everything before this was sent.
    var handOver = false
    /// Written on this phone: then only this is sent, never the sound.
    var said: Said?
    /// For the test run: how long writing took and how sure it was.
    var writeMs: Int?
    var sure: Float?
    /// The phone writes, but did not understand this one: its sound goes, if it gets through.
    var unsure = false

    struct Said: Equatable, Sendable { let text: String; let poor: Bool; var unclear = false; var stop = false; var verses: [String] = []; var noVerses: String? }
    private var length: Double?
    var seconds: Double { length ?? Double(samples.count) / 16_000 }

    init(samples: [Float], at: Date, handOver: Bool = false) { self.samples = samples; self.at = at; self.handOver = handOver }

    /// Only the text is needed from here on.
    mutating func forgetSound() { length = seconds; samples = [] }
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
/// While not uploading it only keeps the last sound (see SoundBuffer).
final class ChunkPipe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "khutba.audio")
    private let chunker = SpeechChunker()
    private let passOn: @Sendable ([Float], Date) -> Void
    private let onLevel: @Sendable (Float) -> Void
    private let onPaused: @Sendable () -> Void
    private let onEnd: @Sendable () -> Void
    /// The unfinished piece so far, and how many were finished before it.
    private var onEarly: (@Sendable ([Float], Int) -> Void)?
    private var pieces = 0
    private var earlyAt = 0.0
    private var uploading = false
    private var buffer = SoundBuffer()
    /// Until the server is found, everything is kept.
    private var keep = SoundBuffer.startSeconds

    init(onChunk: @escaping @Sendable ([Float], Date) -> Void,
         onPaused: @escaping @Sendable () -> Void,
         onLevel: @escaping @Sendable (Float) -> Void,
         onEnd: @escaping @Sendable () -> Void) {
        self.passOn = onChunk
        self.onLevel = onLevel
        self.onPaused = onPaused
        self.onEnd = onEnd
    }

    private func onChunk(_ samples: [Float], _ at: Date) {
        pieces += 1
        earlyAt = 0
        passOn(samples, at)
    }

    func listenEarly(_ onEarly: @escaping @Sendable ([Float], Int) -> Void) { queue.async { self.onEarly = onEarly } }

    /// The words of a piece are shown before it is finished (EarlyText).
    private func early() {
        guard let onEarly else { return }
        let seconds = chunker.unfinishedSeconds
        if EarlyText.due(seconds: seconds, last: earlyAt) { onEarly(chunker.unfinished, pieces) }
        earlyAt = seconds
    }

    func feed(_ samples: [Float]) {
        queue.async {
            if self.uploading {
                for c in self.chunker.append(samples) { self.onChunk(c, Date()) }
                self.early()
                self.onLevel(self.chunker.level)
            } else {
                self.buffer.add(samples, keep: self.keep)
                self.measure(samples)
            }
        }
    }

    /// Level while buffering (the chunker is idle then).
    private func measure(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        var sum: Float = 0
        for x in samples { sum += x * x }
        onLevel(min(1, (sum / Float(samples.count)).squareRoot() * 12))
    }

    /// Another phone records: from now on the last seconds are enough.
    func serverFound() { queue.async { self.keep = SoundBuffer.backupSeconds } }

    func setUploading(_ on: Bool, gap: Double?) {
        queue.async {
            guard on != self.uploading else { return }
            self.uploading = on
            self.earlyAt = 0
            guard on else { self.chunker.reset(); return }
            self.keep = SoundBuffer.backupSeconds
            // Taking over: what the server is missing comes first. Each piece
            // carries the time it was spoken, not the time it was cut.
            let missed = self.buffer.take(gapSeconds: gap), rate = self.buffer.rate, now = Date()
            let step = Int(rate / 2)
            var i = 0
            while i < missed.count {
                let end = min(i + step, missed.count)
                for c in self.chunker.append(Array(missed[i..<end])) {
                    self.onChunk(c, now.addingTimeInterval(-Double(missed.count - end) / rate))
                }
                i = end
            }
        }
    }

    /// The microphone was taken away: do not wait for the end of the sentence.
    func pause() {
        queue.async {
            if self.uploading, let rest = self.chunker.flush() { self.onChunk(rest, Date()) }
            // A backup's seconds from before the call would be out of place
            // later; what never reached the server is kept and sent.
            if self.keep == SoundBuffer.backupSeconds { self.buffer.clear() }
            self.onPaused()
        }
    }

    func finish() {
        queue.async {
            if self.uploading, let rest = self.chunker.flush() { self.onChunk(rest, Date()) }
            self.onEnd()
        }
    }
}

enum DemoScript {
    #if DEBUG
    /// Only for the screenshots of the build.
    static var blocks: [[TranslatedSegment]] {
        let lang = Languages.currentTarget
        return blockScript.map { $0.map { ar, words in TranslatedSegment(arabic: ar, english: words[lang] ?? words["en"]!, isQuran: false) } }
    }

    private static let blockScript: [[(String, [String: String])]] = [
        [("وكل يوم يمضي يقربنا من لقاء الله", [
            "en": "Every day that passes brings us closer to meeting Allah.",
            "de": "Jeder Tag, der vergeht, bringt uns der Begegnung mit Allah näher.",
            "tr": "Geçen her gün bizi Allah'a kavuşmaya yaklaştırır.",
            "pl": "Każdy mijający dzień przybliża nas do spotkania z Allahem."])],
        [("الصبر ليس ضعفا بل هو قوة", [
            "en": "Patience is not weakness, it is strength.",
            "de": "Geduld ist keine Schwäche, sondern Stärke.",
            "tr": "Sabır zayıflık değil, güçtür.",
            "pl": "Cierpliwość nie jest słabością, lecz siłą."]),
         ("ومن صبر اليوم فرح غدا", [
            "en": "Whoever is patient today will rejoice tomorrow.",
            "de": "Wer heute geduldig ist, freut sich morgen.",
            "tr": "Bugün sabreden yarın sevinir.",
            "pl": "Kto dziś jest cierpliwy, jutro będzie się radował."]),
         ("فاصبروا وأعينوا إخوانكم", [
            "en": "So be patient and help your brothers and sisters.",
            "de": "Seid also geduldig und helft euren Geschwistern.",
            "tr": "Öyleyse sabredin ve kardeşlerinize yardım edin.",
            "pl": "Bądźcie więc cierpliwi i pomagajcie swoim braciom i siostrom."])],
        [("بروا والديكم وصلوا أرحامكم", [
            "en": "Be good to your parents and keep the ties with your relatives.",
            "de": "Seid gut zu euren Eltern und haltet die Verbindung zu euren Verwandten.",
            "tr": "Anne babanıza iyi davranın ve akrabalarınızla bağınızı koruyun.",
            "pl": "Bądźcie dobrzy dla rodziców i podtrzymujcie więzi z krewnymi."]),
         ("وأحسنوا إلى جيرانكم", [
            "en": "And be good to your neighbours.",
            "de": "Und seid gut zu euren Nachbarn.",
            "tr": "Komşularınıza da iyi davranın.",
            "pl": "Bądźcie też dobrzy dla sąsiadów."])]
    ]
    #endif

    /// In the reading language where we have it, else English.
    static var responses: [(String, TranslateResponse)] {
        let lang = Languages.currentTarget
        return script.map { heard, lines in
            (heard, TranslateResponse(segments: lines.map { line in
                switch line {
                case .verse(let ar): return TranslatedSegment(arabic: ar, english: "", isQuran: true)
                case .said(let ar, let words): return TranslatedSegment(arabic: ar, english: lang == "ar" ? ar : words[lang] ?? words["en"]!, isQuran: false)
                }
            }, remainder: ""))
        }
    }

    private enum Line { case said(String, [String: String]), verse(String) }

    /// A short khutbah about patience, written for the app.
    private static let script: [(String, [Line])] = [
        ("إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا", [
            .said("إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا", [
                "en": "All praise is due to Allah. We praise Him, seek His help and His forgiveness, and we seek refuge in Allah from the evils of our own selves.",
                "de": "Alles Lob gebührt Allah. Wir preisen Ihn, bitten Ihn um Hilfe und Vergebung und suchen Zuflucht bei Allah vor dem Übel in uns selbst.",
                "tr": "Hamd Allah'a mahsustur. O'na hamd eder, O'ndan yardım ve bağışlanma dileriz. Nefislerimizin şerrinden Allah'a sığınırız.",
                "pl": "Wszelka chwała należy się Allahowi. Wychwalamy Go, prosimy Go o pomoc i przebaczenie i szukamy u Allaha schronienia przed złem w nas samych."]),
            .verse("يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون")]),
        ("أيها الناس إن الدنيا دار ممر والآخرة دار مقر", [
            .said("أيها الناس إن الدنيا دار ممر والآخرة دار مقر فخذوا من ممركم لمقركم", [
                "en": "O people, this world is a place of passing, and the Hereafter is the place of staying. So take from your passage provision for your stay.",
                "de": "Ihr Menschen, diese Welt ist ein Durchgang, und das Jenseits ist die Bleibe. Nehmt also von eurem Durchgang etwas für eure Bleibe mit.",
                "tr": "Ey insanlar, bu dünya bir geçit yeridir, ahiret ise kalınacak yerdir. Geçtiğiniz yerden kalacağınız yer için azık alın.",
                "pl": "Ludzie, ten świat jest miejscem przejścia, a życie ostateczne miejscem pobytu. Zabierzcie więc z drogi zapasy na miejsce, w którym zostaniecie."])]),
        ("الصبر ليس ضعفا بل هو قوة", [
            .said("الصبر ليس ضعفا بل هو قوة", [
                "en": "Patience is not weakness, it is strength.",
                "de": "Geduld ist keine Schwäche, sondern Stärke.",
                "tr": "Sabır zayıflık değil, güçtür.",
                "pl": "Cierpliwość nie jest słabością, lecz siłą."]),
            .verse("يا أيها الذين آمنوا استعينوا بالصبر والصلاة إن الله مع الصابرين")]),
        ("بروا والديكم وصلوا أرحامكم", [
            .said("بروا والديكم وصلوا أرحامكم", [
                "en": "Be good to your parents and keep the ties with your relatives.",
                "de": "Seid gut zu euren Eltern und haltet die Verbindung zu euren Verwandten.",
                "tr": "Anne babanıza iyi davranın ve akrabalarınızla bağınızı koparmayın.",
                "pl": "Bądźcie dobrzy dla rodziców i podtrzymujcie więzi z krewnymi."]),
            .said("وأحسنوا إلى جيرانكم", [
                "en": "And be good to your neighbours.",
                "de": "Und seid gut zu euren Nachbarn.",
                "tr": "Komşularınıza da iyilik edin.",
                "pl": "Bądźcie też dobrzy dla sąsiadów."])]),
        ("فلنبدأ من اليوم بعمل صالح ولو كان صغيرا", [
            .said("فلنبدأ من اليوم بعمل صالح ولو كان صغيرا", [
                "en": "So let us begin today with a good deed, even if it is small.",
                "de": "Beginnen wir also heute mit einer guten Tat, auch wenn sie klein ist.",
                "tr": "Öyleyse bugün, küçük de olsa, iyi bir işle başlayalım.",
                "pl": "Zacznijmy więc już dziś od dobrego uczynku, choćby był mały."]),
            .verse("إن الله يأمر بالعدل والإحسان وإيتاء ذي القربى وينهى عن الفحشاء والمنكر والبغي يعظكم لعلكم تذكرون")])
    ]
}
