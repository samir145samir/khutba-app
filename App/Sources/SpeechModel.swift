import Combine
import CryptoKit
import Foundation
import KhutbaCore
import Network
import UIKit
import UserNotifications

/// "Your phone writes the text": the files for one language and the check
/// whether this phone is fast enough. Without it a phone can only read khutbahs
/// in this language along: their sound never leaves the phone. The sound of
/// languages without a download goes to OpenAI, after the person has agreed.
///
/// The download belongs to iOS (background session): it goes on while the app
/// is closed. `go()` looks at what is on the disk and does the next step, so
/// it can be called at any time and picks up after every interruption.
@MainActor
final class SpeechModel: ObservableObject {
    static let arabic = SpeechModel(.arabic), turkish = SpeechModel(.turkish)
    static let all = [arabic, turkish]
    static func of(_ language: String) -> SpeechModel? { all.first { $0.package.language == language } }
    /// For the language chosen for the khutbah. nil: its sound goes to OpenAI.
    static var current: SpeechModel? { of(Languages.currentSource) }

    let package: SpeechPackage
    var megabytes: Int { package.megabytes }
    /// Its files are whole. (Its speed test waits for a moment when nothing is recorded.)
    var canHear: Bool { wanted && hasFiles && [.ready, .checking].contains(state) }
    var lacksSpace: Bool { if case .noSpace = state { return true } else { return false } }

    enum State: Equatable {
        case off
        case loading(Int)          // megabytes on the phone
        case waitingForWiFi, waitingForInternet
        case checking, ready
        case noSpace(Int64)        // bytes that are missing
        case failed, tooOld
    }

    @Published private(set) var state: State = .off
    /// The person wants to translate with this phone.
    @Published private(set) var wanted: Bool
    /// The files are on this phone (for the row "Delete download").
    @Published private(set) var hasFiles = false { didSet { if hasFiles != oldValue { Push.shared.refresh() } } }
    /// A khutbah is recorded: no test may slow it down, and nothing is deleted.
    @Published private(set) var recording = false { didSet { if !recording && oldValue && state == .checking { step() } } }

    private let d = UserDefaults.standard
    private struct Key {
        let wanted, mobile, tested, slow, tries, asked: String
        init(_ p: SpeechPackage) {
            wanted = p.key("phoneWrites"); mobile = p.key("speechMobileData"); tested = p.key("speechTested")
            slow = p.key("speechTooSlow"); tries = p.key("speechTestTries"); asked = p.key("speechAsked")
        }
    }
    private let key: Key

    private var loader: SpeechLoader?
    private var progress: [String: Int64] = [:]
    private var broken: [String: Int] = [:]
    private var path: NWPath?
    private var monitor: NWPathMonitor?
    private var working = false, again = false
    /// Pictures of the build: nothing real happens.
    private var frozen = false, frozenWeak = false

    private init(_ package: SpeechPackage) {
        self.package = package
        let key = Key(package)
        self.key = key
        wanted = UserDefaults.standard.bool(forKey: key.wanted)
        #if DEBUG
        // One of the two is set: the other one looks the same.
        if let picture = UserDefaults.standard.string(forKey: package.debugKey("speechState")) { freeze(picture); return }
        if let picture = SpeechPackage.all.compactMap({ UserDefaults.standard.string(forKey: $0.debugKey("speechState")) }).first { freeze(picture); return }
        if SpeechPackage.all.contains(where: { UserDefaults.standard.string(forKey: $0.debugKey("localModelDir"))?.isEmpty == false }) {
            frozen = true
            state = package.files.allSatisfy { Self.size(whole($0)) > 0 } ? .ready : .off
            wanted = state == .ready
            hasFiles = wanted
            return
        }
        #endif
        hasFiles = complete
        // There was a switch until Build 39. Now what is loaded is used.
        if hasFiles && !wanted && !tooOld { set(wanted: true) }
        // An unfinished test is repeated when the app is in front.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.state != .ready { self?.step() } }
        }
        // Leaving the app in the middle of the test says nothing about the phone.
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.state == .checking { self?.d.set(0, forKey: key.tries) } }
        }
        step()
    }

    // MARK: What the rest of the app asks

    /// What writes the next khutbah on this phone. nil: its sound is sent.
    static var writing: SpeechPackage? { current.flatMap { $0.wanted && $0.state == .ready ? $0.package : nil } }
    /// The khutbah is in a language the phone cannot write.
    static var sendsSound: Bool { SpeechPackage.of(Languages.currentSource) == nil || sendsTestSound }
    /// This phone can translate a khutbah now.
    static var canTranslate: Bool { writing != nil || sendsSound }
    /// For the owner's notification "please load it": is it there? nil: this
    /// phone needs none for its khutbahs or cannot use it.
    static var loaded: Bool? { current.flatMap { $0.tooOld ? nil : $0.hasFiles } }
    /// What the person must have agreed to before.
    static var consentNeeded: Int { writing != nil ? SendConsent.textOnly : SendConsent.allSound }
    static func setRecording(_ on: Bool) { all.forEach { $0.recording = on } }
    /// Only for the build's own tests, which play tones instead of speech.
    static var sendsTestSound: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "testSound")
        #else
        return false
        #endif
    }

    // MARK: The switch

    enum Ask: Equatable { case language, download }

    /// Every phone that can write is asked once, after the first start, for
    /// which language it may load the speech recognition (size named first: App
    /// Review 4.2.3). Whoever has chosen a language already is asked for that one.
    static var ask: Ask? {
        #if DEBUG   // the build's tests are only asked for the picture
        if UserDefaults.standard.bool(forKey: "askLanguage") { return all.contains(where: \.asked) ? nil : .language }
        guard UserDefaults.standard.bool(forKey: "askDownload") else { return nil }
        #endif
        guard UserDefaults.standard.string(forKey: "sourceLang") == nil else { return current?.open == true ? .download : nil }
        return all.allSatisfy(\.open) ? .language : nil
    }

    private var asked: Bool { d.bool(forKey: key.asked) }
    private var open: Bool { !wanted && !tooOld && !hasFiles && !asked }

    /// The language of the khutbah, asked at the first start. nil: not now.
    static func answer(language: String?) {
        all.forEach { $0.d.set(true, forKey: $0.key.asked) }
        guard let language else { return }
        UserDefaults.standard.set(language, forKey: "sourceLang")
        SpeechDownload.shared.turn(true)
    }

    static func answer(_ yes: Bool) {
        all.forEach { $0.d.set(true, forKey: $0.key.asked) }
        if yes { SpeechDownload.shared.turn(true) }
    }

    /// The other one is there and this one is not: it is loaded without a
    /// question, but only over Wi-Fi.
    fileprivate func loadQuietly() {
        guard !frozen, !wanted, !tooOld else { return }
        set(wanted: true)
        broken = [:]
        step()
    }

    fileprivate func turn(_ on: Bool) {
        guard !frozen, on != wanted else { return }
        if on && tooWeak { state = .tooOld; return }
        if on { d.removeObject(forKey: key.slow); d.set(0, forKey: key.tries) }
        set(wanted: on)
        if on {
            // Whoever agrees now may load over mobile data too. Only downloads
            // from an older version still wait for the Wi-Fi they were promised.
            d.set(true, forKey: key.mobile)
            broken = [:]
            if let missing = missingSpace(free: SpeechModel.freeSpace()) { giveUp(.noSpace(missing)); return }
            step()
        } else {
            stopLoading()
            state = .off
        }
    }

    fileprivate func useMobileData() {
        guard !frozen, wanted, !hasFiles else { return }
        d.set(true, forKey: key.mobile)
        // Begins anew: a stopped download remembers that it was for Wi-Fi only.
        for f in package.files { try? FileManager.default.removeItem(at: resume(f)) }
        progress = [:]
        loader?.cancelAll { [weak self] in self?.step() }
    }

    fileprivate func tryAgain() {
        guard !frozen, state == .failed else { return }
        broken = [:]
        step()
    }

    /// Also in the middle of a download. This phone can then not translate
    /// khutbahs in this language any more.
    fileprivate func deleteFiles() {
        guard !frozen, !recording else { return }
        set(wanted: false)
        stopLoading()
        removeFiles()
        state = tooOld ? .tooOld : .off
    }

    // MARK: The next step

    /// iPhone 13 and later (also the SE of 2022): older ones would get warm. The
    /// engine itself needs a processor with "dot product".
    private static let fastChip: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        var has: Int32 = 0, size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.optional.arm.FEAT_DotProd", &has, &size, nil, 0) == 0, has == 1 else { return false }
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }   // "iPhone14,5"
        guard model.hasPrefix("iPhone"), let year = Int(model.dropFirst(6).prefix { $0.isNumber }) else { return true }
        return year >= 14
        #endif
    }()

    /// No try can change this. (3 GB of memory: iOS would close the app.)
    var tooWeak: Bool {
        ProcessInfo.processInfo.physicalMemory < 3_500_000_000 || !Self.fastChip || frozenWeak
    }

    /// Too weak, or too slow in the test. The person can start the test again.
    private var tooOld: Bool { tooWeak || d.string(forKey: key.slow) == package.version }

    /// One step at a time; a call in between is made up for at the end.
    private func step() {
        guard !frozen else { return }
        guard !working else { again = true; return }
        working = true
        Task {
            repeat { again = false; await go() } while again
            working = false
        }
    }

    private func go() async {
        if tooOld {
            if wanted { set(wanted: false) }
            state = .tooOld
            return
        }
        guard wanted else { return }
        // Loaded files are checked before they get their real name.
        for f in package.files where Self.size(part(f)) > 0 {
            if package.files.allSatisfy({ isThere($0) }) { state = .checking }
            let good = await check(f)
            guard wanted else { stopLoading(); return }
            if good {
                try? FileManager.default.removeItem(at: whole(f))
                try? FileManager.default.moveItem(at: part(f), to: whole(f))
            } else {
                try? FileManager.default.removeItem(at: part(f))
                progress[f.name] = nil
                broken[f.name, default: 0] += 1
            }
        }
        hasFiles = complete
        if hasFiles {
            stopWatching()
            loader?.cancelAll {}
            if d.string(forKey: key.tested) == package.version { state = .ready } else { await test() }
            return
        }
        if broken.values.contains(where: { $0 >= 3 }) { state = .failed; return }
        await load()
    }

    /// Off again, and the row says why.
    private func giveUp(_ why: State) {
        set(wanted: false)
        stopLoading()
        state = why
    }

    private func set(wanted on: Bool) {
        wanted = on
        d.set(on, forKey: key.wanted)
        if !on { d.removeObject(forKey: key.mobile) }
    }

    // MARK: Download

    /// Also called when iOS wakes the app because a download has ended.
    @discardableResult
    private func openLoader() -> SpeechLoader {
        if let loader { return loader }
        let l = SpeechLoader(package, onProgress: { [weak self] name, bytes in
            Task { @MainActor in
                guard let self, self.wanted else { return }
                self.progress[name] = bytes
                self.showProgress()
            }
        }, onEnd: { [weak self] name, worked in
            Task { @MainActor in self?.ended(name, worked) }
        })
        loader = l
        return l
    }

    func backgroundEvents(_ done: @escaping () -> Void) {
        guard !frozen else { done(); return }
        openLoader().whenDelivered = done
    }

    private func load() async {
        watch()
        let first = loader == nil
        let loader = openLoader()
        // Just started: iOS first hands over what was finished meanwhile.
        if first { try? await Task.sleep(nanoseconds: 1_000_000_000) }
        let running = await loader.running()
        guard wanted else { return }
        for (name, bytes) in running { progress[name] = max(progress[name] ?? 0, bytes) }
        // iOS can take a while to answer; the screen must not wait for it.
        let free = await Task.detached { SpeechModel.freeSpace() }.value
        guard wanted else { return }
        if let missing = missingSpace(free: free) { giveUp(.noSpace(missing)); return }
        for f in package.files where !isThere(f) && running[f.name] == nil {
            loader.start(f, mobile: d.bool(forKey: key.mobile))
        }
        showProgress(begins: true)
    }

    private func ended(_ name: String, _ worked: Bool) {
        guard wanted else { stopLoading(); return }
        if worked { step(); return }
        // iOS waits for a missing connection by itself; this is something else.
        let tries = (broken[name] ?? 0) + 1
        broken[name] = tries
        Task {
            try? await Task.sleep(nanoseconds: UInt64(tries) * 3_000_000_000)
            step()
        }
    }

    /// `begins`: a download starts now, whatever was shown before.
    private func showProgress(begins: Bool = false) {
        guard wanted, begins || ![.checking, .ready, .failed].contains(state) else { return }
        let now: State
        if let path, path.status != .satisfied { now = .waitingForInternet }
        else if let path, path.isExpensive, !d.bool(forKey: key.mobile) { now = .waitingForWiFi }
        else {
            let bytes = package.files.reduce(Int64(0)) { $0 + (isThere($1) ? $1.bytes : min(progress[$1.name] ?? 0, $1.bytes)) }
            now = .loading(Int(bytes / 1_000_000))
        }
        if state != now { state = now }
    }

    private func watch() {
        guard monitor == nil else { return }
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self, self.monitor != nil else { return }
                self.path = path
                self.showProgress()
            }
        }
        m.start(queue: DispatchQueue(label: "khutba.speech.net"))
        monitor = m
    }

    private func stopWatching() { monitor?.cancel(); monitor = nil; path = nil }

    private func stopLoading() {
        stopWatching()
        progress = [:]
        // Also downloads from before the app was closed.
        openLoader().cancelAll {}
        for f in package.files {
            try? FileManager.default.removeItem(at: part(f))
            try? FileManager.default.removeItem(at: resume(f))
        }
        hasFiles = complete
        if !hasFiles { removeFiles() }   // no half download without a delete button
    }

    private func removeFiles() {
        try? FileManager.default.removeItem(at: package.folder)
        d.removeObject(forKey: key.tested)
        hasFiles = false
    }

    /// Bytes to free before both files fit, with some room for the phone itself.
    private func missingSpace(free: Int64?) -> Int64? {
        let need = package.files.reduce(Int64(0)) { sum, f in
            sum + (isThere(f) ? 0 : f.bytes - min(progress[f.name] ?? 0, f.bytes))
        }
        guard need > 0, let free else { return nil }
        let missing = need + 150_000_000 - free
        return missing > 0 ? max(missing, 10_000_000) : nil
    }

    nonisolated static func freeSpace() -> Int64? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
    }

    // MARK: Is this phone fast enough?

    /// 15 s of sound must be done in under a third of the time (real speech
    /// takes longer than the test sound). Measured only while the app
    /// is in front and nothing else runs; otherwise it waits for that.
    private func test() async {
        state = .checking
        let app = UIApplication.shared
        guard app.applicationState == .active, !recording else { return }
        // Closed by iOS in the middle of it again and again: too little memory.
        let tries = d.integer(forKey: key.tries) + 1
        d.set(tries, forKey: key.tries)
        if tries > 3 { tooSlow(); return }
        LocalSpeech.shared.begin()
        defer { LocalSpeech.shared.end() }
        let sound = Self.testSound()
        var best: TimeInterval?
        for _ in 0..<2 {
            guard let t = await LocalSpeech.shared.time(sound, package) else { break }
            best = min(best ?? t, t)
        }
        d.set(0, forKey: key.tries)
        guard wanted else { return }
        let info = ProcessInfo.processInfo
        let held = info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
        if app.applicationState != .active || recording { return }   // slowed down by that: once more later
        if let best, best <= 4.5 { d.set(package.version, forKey: key.tested); state = .ready; return }
        // Slow only because it is hot or saves power: it may write (the policy
        // watches it) and is measured again another day.
        if best != nil && held { d.set(package.version, forKey: key.tested); state = .ready; return }
        tooSlow()
    }

    private func tooSlow() {
        d.set(package.version, forKey: key.slow)
        d.set(0, forKey: key.tries)
        set(wanted: false)
        state = .tooOld
    }

    /// Something like a voice: tones that change, with noise and short pauses.
    private static func testSound() -> [Float] {
        var out = [Float](repeating: 0, count: 15 * 16_000)
        var phase = 0.0
        for i in out.indices {
            let t = Double(i) / 16_000
            phase += (140 + 40 * sin(t * 2.1)) / 16_000
            let syllable = max(0, sin(t * 2 * .pi * 2.5))
            var v = 0.0
            for h in 1...8 { v += sin(2 * .pi * phase * Double(h)) / Double(h) }
            out[i] = Float(v * syllable * 0.12) + Float.random(in: -0.01...0.01)
        }
        return out
    }

    // MARK: Files

    private func whole(_ f: SpeechPackage.File) -> URL { package.whole(f) }
    private func part(_ f: SpeechPackage.File) -> URL { package.part(f) }
    private func resume(_ f: SpeechPackage.File) -> URL { package.resume(f) }
    private func isThere(_ f: SpeechPackage.File) -> Bool { package.isThere(f) }
    private var complete: Bool { package.files.allSatisfy { Self.size(whole($0)) == $0.bytes } }

    nonisolated static func size(_ url: URL) -> Int64 {
        // Asked anew each time (a URL remembers its first answer).
        Int64((try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    /// Size and checksum, read bit by bit, away from the main thread.
    private func check(_ f: SpeechPackage.File) async -> Bool { await Self.isWhole(part(f), f) }

    nonisolated static func isWhole(_ part: URL, _ f: SpeechPackage.File) async -> Bool {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                guard Self.size(part) == f.bytes, let file = try? FileHandle(forReadingFrom: part) else { cont.resume(returning: false); return }
                defer { try? file.close() }
                var hash = SHA256()
                var more = true
                while more {
                    autoreleasepool {
                        if let data = try? file.read(upToCount: 1 << 20), !data.isEmpty { hash.update(data: data) } else { more = false }
                    }
                }
                let hex = hash.finalize().map { String(format: "%02x", $0) }.joined()
                cont.resume(returning: hex == f.sha256)
            }
        }
    }

    #if DEBUG
    /// -speechState (Arabic), -speechStateTr (Turkish) off|loading|counting|wifi|checking|ready|nospace|failed|old|files
    private func freeze(_ picture: String) {
        frozen = true
        wanted = !["off", "old", "slow", "nospace"].contains(picture)
        switch picture {
        case "loading": state = .loading(megabytes * 4 / 9)
        case "counting":   // a download that runs, for LanguageMenuTests
            state = .loading(0)
            // Slow enough for the test, which waits until the screen rests.
            Task { while true { for mb in 1..<megabytes { try? await Task.sleep(for: .milliseconds(1500)); state = .loading(mb) } } }
        case "wifi": state = .waitingForWiFi
        case "offline": state = .waitingForInternet
        case "checking": state = .checking
        case "ready": state = .ready; hasFiles = true
        case "nospace": state = .noSpace(620_000_000)
        case "failed": state = .failed
        case "old": state = .tooOld; frozenWeak = true
        case "slow": state = .tooOld
        default: break
        }
    }
    #endif
}

/// Arabic and Turkish are one download for the person: always both, whichever
/// is chosen. Turkish khutbahs need Arabic for the verses of the Quran, and
/// Turkish is small. A khutbah asks only for its own language (`SpeechModel`),
/// so it can begin while the other one still loads.
@MainActor
final class SpeechDownload: ObservableObject {
    static let shared = SpeechDownload()
    typealias State = SpeechModel.State

    private let all = SpeechModel.all
    private var follow: Set<AnyCancellable> = []

    private init() {
        for one in all { one.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &follow) }
        // Until Build 43 each language was loaded alone.
        if all.contains(where: \.wanted) { all.forEach { $0.loadQuietly() } }
    }

    var megabytes: Int { all.reduce(0) { $0 + $1.megabytes } }
    var tooWeak: Bool { all.allSatisfy(\.tooWeak) }
    var hasFiles: Bool { all.contains(where: \.hasFiles) }
    var recording: Bool { all.contains(where: \.recording) }
    var canLoad: Bool {
        switch state {
        case .off, .failed, .tooOld, .noSpace: return true
        default: return false
        }
    }

    /// Ready only when both are.
    var state: State {
        // Too slow for one language: the other one counts, unless that one is chosen.
        let able = all.filter { $0.state != .tooOld }
        if able.isEmpty || SpeechModel.current?.state == .tooOld { return .tooOld }
        let states = able.map(\.state)
        if let full = able.first(where: \.lacksSpace) { return full.state }
        if states.contains(.failed) { return .failed }
        if able.contains(where: { $0.state == .off && !$0.wanted }) { return .off }
        if states.contains(.waitingForInternet) { return .waitingForInternet }
        if states.contains(.waitingForWiFi) { return .waitingForWiFi }
        if states.allSatisfy({ $0 == .ready }) { return .ready }
        if able.allSatisfy({ $0.hasFiles || $0.state == .checking }) { return .checking }
        return .loading(able.reduce(megabytes - able.reduce(0) { $0 + $1.megabytes }) { sum, one in
            if case .loading(let mb) = one.state { return sum + mb }
            return sum + (one.hasFiles || one.state == .checking ? one.megabytes : 0)
        })
    }

    /// Off is only offered while nothing is there yet. Later there is "delete".
    func turn(_ on: Bool) { all.forEach { $0.turn(on) } }
    func useMobileData() { all.forEach { $0.useMobileData() } }
    func tryAgain() { all.forEach { $0.tryAgain() } }
    func deleteFiles() { all.forEach { $0.deleteFiles() } }
}

extension SpeechPackage {
    func whole(_ f: File) -> URL { folder.appendingPathComponent(f.name) }
    /// Loaded but not checked.
    func part(_ f: File) -> URL { folder.appendingPathComponent(f.name + ".part") }
    /// What iOS needs to go on with a broken download.
    func resume(_ f: File) -> URL { folder.appendingPathComponent(f.name + ".resume") }
    /// Nothing left to load for this file.
    func isThere(_ f: File) -> Bool { SpeechModel.size(whole(f)) == f.bytes || SpeechModel.size(part(f)) > 0 }

    /// The folder, not in the iCloud backup: the files can be loaded again.
    func makeFolder() {
        var url = folder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
    }
}

/// The download itself. iOS calls it on a queue of its own, also when the app
/// was started again only for this.
final class SpeechLoader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let package: SpeechPackage
    private let onProgress: @Sendable (String, Int64) -> Void
    /// false: it did not work (what is there so far is kept).
    private let onEnd: @Sendable (String, Bool) -> Void
    /// iOS wants to know when the app has dealt with everything.
    var whenDelivered: (() -> Void)?

    private var session: URLSession!
    private var shown: [String: Int64] = [:]   // delegate queue only

    init(_ package: SpeechPackage, onProgress: @escaping @Sendable (String, Int64) -> Void, onEnd: @escaping @Sendable (String, Bool) -> Void) {
        self.package = package
        self.onProgress = onProgress
        self.onEnd = onEnd
        super.init()
        let c = URLSessionConfiguration.background(withIdentifier: SpeechLoader.name(package))
        c.sessionSendsLaunchEvents = true
        c.isDiscretionary = false
        c.httpMaximumConnectionsPerHost = 2
        session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }

    /// A session of its own for each language: one can be stopped alone.
    static func name(_ p: SpeechPackage) -> String { p.key("openkhutbah.speech") }

    func start(_ f: SpeechPackage.File, mobile: Bool) {
        package.makeFolder()
        let task: URLSessionDownloadTask
        if let data = try? Data(contentsOf: package.resume(f)) {
            try? FileManager.default.removeItem(at: package.resume(f))
            task = session.downloadTask(withResumeData: data)
        } else {
            guard let url = package.url(f) else { return }
            var req = URLRequest(url: url)
            req.allowsCellularAccess = mobile
            req.allowsExpensiveNetworkAccess = mobile   // also a hotspot of another phone
            task = session.downloadTask(with: req)
        }
        task.taskDescription = f.name
        task.countOfBytesClientExpectsToReceive = f.bytes
        task.resume()
    }

    /// Files that are being loaded, also from before the app was closed.
    func running() async -> [String: Int64] {
        var out: [String: Int64] = [:]
        for t in await session.allTasks where t.state == .running || t.state == .suspended {
            if let name = t.taskDescription { out[name] = t.countOfBytesReceived }
        }
        return out
    }

    func cancelAll(_ done: @escaping @MainActor () -> Void) {
        session.getAllTasks { tasks in
            // Marked, so the end of it is not taken for a failure.
            tasks.forEach { $0.taskDescription = nil; $0.cancel() }
            Task { @MainActor in done() }
        }
    }

    private func file(_ task: URLSessionTask) -> SpeechPackage.File? { package.files.first { $0.name == task.taskDescription } }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let f = file(downloadTask), abs(totalBytesWritten - (shown[f.name] ?? 0)) >= 1_000_000 else { return }
        shown[f.name] = totalBytesWritten
        onProgress(f.name, totalBytesWritten)
    }

    /// The file is gone when this returns, so it is moved right here.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let f = file(downloadTask), let code = (downloadTask.response as? HTTPURLResponse)?.statusCode,
              (200..<300).contains(code), !package.isThere(f) else { return }
        package.makeFolder()
        try? FileManager.default.removeItem(at: package.part(f))
        try? FileManager.default.moveItem(at: location, to: package.part(f))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let f = file(task) else { return }
        // After an answer like "address expired" the next try begins anew.
        if let data = (error as NSError?)?.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            package.makeFolder()
            try? data.write(to: package.resume(f), options: .atomic)
        }
        let worked = error == nil && package.isThere(f)
        onEnd(f.name, worked)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { self.whenDelivered?(); self.whenDelivered = nil }
    }
}

/// Only needed because iOS reports the end of a background download here.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        #if !STORE
        if identifier == SpeechLoader.name(.translation) { LocalModel.shared.backgroundEvents(completionHandler); return }
        #endif
        guard let model = SpeechModel.all.first(where: { SpeechLoader.name($0.package) == identifier }) else { completionHandler(); return }
        model.backgroundEvents(completionHandler)
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Push.shared.got(token.map { String(format: "%02x", $0) }.joined())
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// The phone's own notes are about the khutbah: a tap leads to it.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard Notices.Kind(rawValue: response.notification.request.identifier) != nil else { return }
        await MainActor.run { Router.shared.tab = .live }
    }

    /// While the app is open nothing slides over the khutbah, only the forgotten
    /// pause is worth a banner. A message of the owner waits in the list, the
    /// phone's other ones have done their work.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier == Notices.Kind.paused.rawValue { return [.banner, .list] }
        return notification.request.trigger is UNPushNotificationTrigger ? .list : []
    }
}
