import Combine
import CryptoKit
import Foundation
import KhutbaCore
import Network
import UIKit

/// "Your phone writes the text": the download of the speech model and the check
/// whether this phone is fast enough. Without it a phone can only read Arabic
/// khutbahs along: Arabic sound never leaves the phone. The sound of other
/// languages goes to OpenAI, after the person has agreed.
///
/// The download belongs to iOS (background session): it goes on while the app
/// is closed. `go()` looks at what is on the disk and does the next step, so
/// it can be called at any time and picks up after every interruption.
@MainActor
final class SpeechModel: ObservableObject {
    static let shared = SpeechModel()
    static let megabytes = 473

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
    @Published private(set) var hasFiles = false
    /// A khutbah is recorded: no test may slow it down.
    var recording = false { didSet { if !recording && oldValue && state == .checking { step() } } }

    private let d = UserDefaults.standard
    private enum Key {
        static let wanted = "phoneWrites"
        static let mobile = "speechMobileData", tested = "speechTested", slow = "speechTooSlow", tries = "speechTestTries"
        static let asked = "speechAsked"
    }

    private var loader: SpeechLoader?
    private var progress: [String: Int64] = [:]
    private var broken: [String: Int] = [:]
    private var path: NWPath?
    private var monitor: NWPathMonitor?
    private var working = false, again = false
    /// Pictures of the build: nothing real happens.
    private var frozen = false

    private init() {
        wanted = UserDefaults.standard.bool(forKey: Key.wanted)
        #if DEBUG
        if let picture = UserDefaults.standard.string(forKey: "speechState") { freeze(picture); return }
        if let dir = UserDefaults.standard.string(forKey: "localModelDir"), !dir.isEmpty {
            frozen = true
            state = SpeechFiles.all.allSatisfy { Self.size(Self.final($0)) > 0 } ? .ready : .failed
            return
        }
        #endif
        hasFiles = Self.complete
        // An unfinished test is repeated when the app is in front.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.state != .ready { self?.step() } }
        }
        // Leaving the app in the middle of the test says nothing about the phone.
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.state == .checking { self?.d.set(0, forKey: Key.tries) } }
        }
        step()
    }

    // MARK: What the rest of the app asks

    /// The next khutbah is written on this phone.
    var phoneWrites: Bool { wanted && state == .ready && Languages.currentSource == "ar" }
    /// The khutbah is in a language the phone cannot write.
    static var sendsSound: Bool { Languages.currentSource != "ar" || sendsTestSound }
    /// This phone can translate a khutbah now.
    var canTranslate: Bool { phoneWrites || Self.sendsSound }
    /// What the person must have agreed to before.
    var consentNeeded: Int { phoneWrites ? SendConsent.textOnly : SendConsent.allSound }
    /// Only for the build's own tests, which play tones instead of speech.
    static var sendsTestSound: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "testSound")
        #else
        return false
        #endif
    }

    // MARK: The switch

    /// Every phone that can write is asked once, after the first start, whether
    /// it may load the speech recognition (size named first: App Review 4.2.3).
    var shouldAsk: Bool {
        #if DEBUG   // the build's tests are only asked for the picture
        guard d.bool(forKey: "askDownload") else { return false }
        #endif
        return !wanted && !tooOld && !hasFiles && !d.bool(forKey: Key.asked)
    }

    func answer(_ yes: Bool) {
        d.set(true, forKey: Key.asked)
        if yes { turn(true) }
    }

    func turn(_ on: Bool) {
        guard !frozen, on != wanted else { return }
        if on && tooWeak { state = .tooOld; return }
        if on { d.removeObject(forKey: Key.slow); d.set(0, forKey: Key.tries) }
        set(wanted: on)
        if on {
            // Whoever agrees now may load over mobile data too. Only downloads
            // from an older version still wait for the Wi-Fi they were promised.
            d.set(true, forKey: Key.mobile)
            broken = [:]
            if let missing = missingSpace(free: Self.freeSpace()) { giveUp(.noSpace(missing)); return }
            step()
        } else {
            stopLoading()
            state = .off
        }
    }

    func useMobileData() {
        guard !frozen else { return }
        d.set(true, forKey: Key.mobile)
        // Begins anew: a stopped download remembers that it was for Wi-Fi only.
        for f in SpeechFiles.all { try? FileManager.default.removeItem(at: Self.resume(f)) }
        progress = [:]
        loader?.cancelAll { [weak self] in self?.step() }
    }

    func tryAgain() {
        guard !frozen else { return }
        broken = [:]
        step()
    }

    func deleteFiles() {
        guard !frozen, !wanted else { return }
        removeFiles()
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
        ProcessInfo.processInfo.physicalMemory < 3_500_000_000 || !Self.fastChip || (frozen && state == .tooOld)
    }

    /// Too weak, or too slow in the test. The person can start the test again.
    private var tooOld: Bool { tooWeak || d.string(forKey: Key.slow) == SpeechFiles.version }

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
        for f in SpeechFiles.all where Self.size(Self.part(f)) > 0 {
            if SpeechFiles.all.allSatisfy({ Self.isThere($0) }) { state = .checking }
            let good = await Self.check(f)
            guard wanted else { stopLoading(); return }
            if good {
                try? FileManager.default.removeItem(at: Self.final(f))
                try? FileManager.default.moveItem(at: Self.part(f), to: Self.final(f))
            } else {
                try? FileManager.default.removeItem(at: Self.part(f))
                progress[f.name] = nil
                broken[f.name, default: 0] += 1
            }
        }
        hasFiles = Self.complete
        if hasFiles {
            stopWatching()
            loader?.cancelAll {}
            if d.string(forKey: Key.tested) == SpeechFiles.version { state = .ready } else { await test() }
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
        d.set(on, forKey: Key.wanted)
        if !on { d.removeObject(forKey: Key.mobile) }
    }

    // MARK: Download

    /// Also called when iOS wakes the app because a download has ended.
    @discardableResult
    private func openLoader() -> SpeechLoader {
        if let loader { return loader }
        let l = SpeechLoader(onProgress: { [weak self] name, bytes in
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
        let free = await Task.detached { Self.freeSpace() }.value
        guard wanted else { return }
        if let missing = missingSpace(free: free) { giveUp(.noSpace(missing)); return }
        for f in SpeechFiles.all where !Self.isThere(f) && running[f.name] == nil {
            loader.start(f, mobile: d.bool(forKey: Key.mobile))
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
        else if let path, path.isExpensive, !d.bool(forKey: Key.mobile) { now = .waitingForWiFi }
        else {
            let bytes = SpeechFiles.all.reduce(Int64(0)) { $0 + (Self.isThere($1) ? $1.bytes : min(progress[$1.name] ?? 0, $1.bytes)) }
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
        for f in SpeechFiles.all {
            try? FileManager.default.removeItem(at: Self.part(f))
            try? FileManager.default.removeItem(at: Self.resume(f))
        }
        hasFiles = Self.complete
        if !hasFiles { removeFiles() }   // no half download without a delete button
    }

    private func removeFiles() {
        try? FileManager.default.removeItem(at: SpeechFiles.folder)
        d.removeObject(forKey: Key.tested)
        hasFiles = false
    }

    /// Bytes to free before both files fit, with some room for the phone itself.
    private func missingSpace(free: Int64?) -> Int64? {
        let need = SpeechFiles.all.reduce(Int64(0)) { sum, f in
            sum + (Self.isThere(f) ? 0 : f.bytes - min(progress[f.name] ?? 0, f.bytes))
        }
        guard need > 0, let free else { return nil }
        let missing = need + 150_000_000 - free
        return missing > 0 ? max(missing, 10_000_000) : nil
    }

    nonisolated private static func freeSpace() -> Int64? {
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
        let tries = d.integer(forKey: Key.tries) + 1
        d.set(tries, forKey: Key.tries)
        if tries > 3 { tooSlow(); return }
        LocalSpeech.shared.begin()
        defer { LocalSpeech.shared.end() }
        let sound = Self.testSound()
        var best: TimeInterval?
        for _ in 0..<2 {
            guard let t = await LocalSpeech.shared.time(sound) else { break }
            best = min(best ?? t, t)
        }
        d.set(0, forKey: Key.tries)
        guard wanted else { return }
        let info = ProcessInfo.processInfo
        let held = info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
        if app.applicationState != .active || recording { return }   // slowed down by that: once more later
        if let best, best <= 4.5 { d.set(SpeechFiles.version, forKey: Key.tested); state = .ready; return }
        // Slow only because it is hot or saves power: it may write (the policy
        // watches it) and is measured again another day.
        if best != nil && held { d.set(SpeechFiles.version, forKey: Key.tested); state = .ready; return }
        tooSlow()
    }

    private func tooSlow() {
        d.set(SpeechFiles.version, forKey: Key.slow)
        d.set(0, forKey: Key.tries)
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

    nonisolated private static func final(_ f: SpeechFiles.File) -> URL { SpeechFiles.folder.appendingPathComponent(f.name) }
    /// Loaded but not checked.
    nonisolated static func part(_ f: SpeechFiles.File) -> URL { SpeechFiles.folder.appendingPathComponent(f.name + ".part") }
    /// What iOS needs to go on with a broken download.
    nonisolated static func resume(_ f: SpeechFiles.File) -> URL { SpeechFiles.folder.appendingPathComponent(f.name + ".resume") }

    nonisolated private static func size(_ url: URL) -> Int64 {
        // Asked anew each time (a URL remembers its first answer).
        Int64((try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    /// Nothing left to load for this file.
    nonisolated static func isThere(_ f: SpeechFiles.File) -> Bool { size(final(f)) == f.bytes || size(part(f)) > 0 }

    nonisolated private static var complete: Bool { SpeechFiles.all.allSatisfy { size(final($0)) == $0.bytes } }

    /// The folder, not in the iCloud backup: the files can be loaded again.
    nonisolated static func makeFolder() {
        var url = SpeechFiles.folder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
    }

    /// Size and checksum, read bit by bit, away from the main thread.
    nonisolated private static func check(_ f: SpeechFiles.File) async -> Bool {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                guard size(part(f)) == f.bytes, let file = try? FileHandle(forReadingFrom: part(f)) else { cont.resume(returning: false); return }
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
    /// -speechState off|loading|counting|wifi|checking|ready|nospace|failed|old|files
    private func freeze(_ picture: String) {
        frozen = true
        wanted = !["off", "old", "nospace", "files"].contains(picture)
        switch picture {
        case "loading": state = .loading(210)
        case "counting":   // a download that runs, for LanguageMenuTests
            state = .loading(0)
            // Slow enough for the test, which waits until the screen rests.
            Task { while true { for mb in 1..<Self.megabytes { try? await Task.sleep(for: .milliseconds(1500)); state = .loading(mb) } } }
        case "wifi": state = .waitingForWiFi
        case "offline": state = .waitingForInternet
        case "checking": state = .checking
        case "ready": state = .ready
        case "nospace": state = .noSpace(620_000_000)
        case "failed": state = .failed
        case "old": state = .tooOld
        case "files": hasFiles = true
        default: break
        }
    }
    #endif
}

/// The download itself. iOS calls it on a queue of its own, also when the app
/// was started again only for this.
final class SpeechLoader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (String, Int64) -> Void
    /// false: it did not work (what is there so far is kept).
    private let onEnd: @Sendable (String, Bool) -> Void
    /// iOS wants to know when the app has dealt with everything.
    var whenDelivered: (() -> Void)?

    private var session: URLSession!
    private var shown: [String: Int64] = [:]   // delegate queue only

    init(onProgress: @escaping @Sendable (String, Int64) -> Void, onEnd: @escaping @Sendable (String, Bool) -> Void) {
        self.onProgress = onProgress
        self.onEnd = onEnd
        super.init()
        let c = URLSessionConfiguration.background(withIdentifier: "openkhutbah.speech")
        c.sessionSendsLaunchEvents = true
        c.isDiscretionary = false
        c.httpMaximumConnectionsPerHost = 2
        session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }

    func start(_ f: SpeechFiles.File, mobile: Bool) {
        SpeechModel.makeFolder()
        let task: URLSessionDownloadTask
        if let data = try? Data(contentsOf: SpeechModel.resume(f)) {
            try? FileManager.default.removeItem(at: SpeechModel.resume(f))
            task = session.downloadTask(withResumeData: data)
        } else {
            guard let url = URL(string: SpeechFiles.base + f.name) else { return }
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

    private func file(_ task: URLSessionTask) -> SpeechFiles.File? { SpeechFiles.all.first { $0.name == task.taskDescription } }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let f = file(downloadTask), abs(totalBytesWritten - (shown[f.name] ?? 0)) >= 1_000_000 else { return }
        shown[f.name] = totalBytesWritten
        onProgress(f.name, totalBytesWritten)
    }

    /// The file is gone when this returns, so it is moved right here.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let f = file(downloadTask), let code = (downloadTask.response as? HTTPURLResponse)?.statusCode,
              (200..<300).contains(code), !SpeechModel.isThere(f) else { return }
        SpeechModel.makeFolder()
        try? FileManager.default.removeItem(at: SpeechModel.part(f))
        try? FileManager.default.moveItem(at: location, to: SpeechModel.part(f))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let f = file(task) else { return }
        // After an answer like "address expired" the next try begins anew.
        if let data = (error as NSError?)?.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            SpeechModel.makeFolder()
            try? data.write(to: SpeechModel.resume(f), options: .atomic)
        }
        let worked = error == nil && SpeechModel.isThere(f)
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
        SpeechModel.shared.backgroundEvents(completionHandler)
    }
}
