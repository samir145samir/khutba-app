import AVFoundation
import Network
import os
import UIKit

/// Test run (Settings › Advanced): while recording, the phone sends its own
/// measurements with every audio chunk, so a test can be followed live on
/// openkhutbah.com/admin/test/CODE. On the phone it keeps everything the
/// microphone heard, also what the app took for silence, and a log of every step.
final class TestRun: @unchecked Sendable {

    /// On in the builds for our own phones, until switched off. Never in the App
    /// Store, also when the switch is still on from a build of our own.
    static var enabled: Bool {
        #if STORE
        return false
        #else
        let d = UserDefaults.standard
        return d.object(forKey: "testRun") == nil ? onAtFirst : d.bool(forKey: "testRun")
        #endif
    }
    #if OWNTEST
    static let onAtFirst = true
    #else
    static let onAtFirst = false
    #endif

    /// The last test run: the sound and the log.
    static var lastFiles: [URL] {
        guard let name = UserDefaults.standard.string(forKey: "testRunLastFile") else { return [] }
        let sound = folder.appendingPathComponent(name)
        return [sound, sound.deletingPathExtension().appendingPathExtension("txt")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// All test runs of the last days, for a problem that was noticed later.
    static var recentFiles: [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return all.filter {
            let changed = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return changed.map { -$0.timeIntervalSinceNow < 3 * 86_400 } ?? false
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static let folder: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var dir = docs.appendingPathComponent("testruns", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var keepHere = URLResourceValues()
        keepHere.isExcludedFromBackup = true
        try? dir.setResourceValues(keepHere)
        return dir
    }()

    private let lock = NSLock()
    /// The files are written here, never on the audio thread.
    private let disk = DispatchQueue(label: "khutba.testrun")
    private var file: AVAudioFile?
    private var log: FileHandle?
    private let began = Date()
    /// Loudness of every second (dB, 0 = as loud as possible), logged in tens.
    private var second: [Float] = []
    private var levels: [Int] = []
    private var seq = 0
    private var prevRoundTripMs: Int?

    init() {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = "Testlauf_\(f.string(from: Date())).m4a"
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000,
        ]
        file = try? AVAudioFile(forWriting: Self.folder.appendingPathComponent(name), settings: settings,
                                commonFormat: .pcmFormatFloat32, interleaved: false)
        if file != nil { UserDefaults.standard.set(name, forKey: "testRunLastFile") }
        let text = Self.folder.appendingPathComponent(name).deletingPathExtension().appendingPathExtension("txt")
        FileManager.default.createFile(atPath: text.path, contents: nil)
        log = try? FileHandle(forWritingTo: text)
        DispatchQueue.main.async { UIDevice.current.isBatteryMonitoringEnabled = true }
        NetworkKind.shared.start()
    }

    /// Everything the microphone hears, before the app decides what is speech.
    func sound(_ samples: [Float]) {
        disk.async {
            guard let file = self.file, !samples.isEmpty,
                  let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
            buf.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { src in
                buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
            }
            try? file.write(from: buf)
            self.second += samples
            while self.second.count >= 16_000 {
                self.levels.append(Self.decibels(self.second.prefix(16_000)))
                self.second.removeFirst(16_000)
            }
            if self.levels.count >= 10 { self.line("level", ["db": self.levels], at: Date()); self.levels = [] }
        }
    }

    static func decibels(_ samples: some Collection<Float>) -> Int {
        guard !samples.isEmpty else { return -120 }
        let power = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count)
        return Int((10 * log10(max(power, 1e-12))).rounded())
    }

    /// One step, with the seconds since the start.
    func note(_ event: String, _ details: [String: Any] = [:]) {
        let now = Date()
        // Written as text here: only that crosses to the other queue.
        let text = Self.json(details)
        disk.async { self.line(event, text, at: now) }
    }

    private func line(_ event: String, _ details: [String: Any], at: Date) { line(event, Self.json(details), at: at) }

    private func line(_ event: String, _ details: String, at: Date) {
        let text = String(format: "%.1f\t%@\t%@\n", at.timeIntervalSince(began), event, details)
        try? log?.write(contentsOf: Data(text.utf8))
    }

    private static func json(_ details: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(details),
              let data = try? JSONSerialization.data(withJSONObject: details, options: .sortedKeys) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Measurements for the X-Test-Trace header of one upload.
    func header(chunk: [Float], queuedMs: Int, writeMs: Int? = nil, sure: Float? = nil) -> String {
        lock.lock(); defer { lock.unlock() }
        seq += 1
        var sum: Float = 0
        for x in chunk { sum += x * x }
        let level = chunk.isEmpty ? 0 : min(1, (sum / Float(chunk.count)).squareRoot() * 12)
        var o: [String: Any] = [
            "seq": seq,
            "sec": (Double(chunk.count) / 16_000 * 10).rounded() / 10,
            "level": (Double(level) * 100).rounded() / 100,
            "queuedMs": queuedMs,
            "net": NetworkKind.shared.current,
            "thermal": ProcessInfo.processInfo.thermalState.rawValue,
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
        ]
        if let writeMs { o["writeMs"] = writeMs }
        if let sure, sure.isFinite { o["sure"] = (Double(sure) * 1000).rounded() / 1000 }
        o["freeMB"] = Int(os_proc_available_memory() / 1_048_576)
        let battery = UIDevice.current.batteryLevel
        if battery >= 0 { o["battery"] = (Double(battery) * 100).rounded() / 100 }
        o["charging"] = [.charging, .full].contains(UIDevice.current.batteryState)
        if let prevRoundTripMs { o["prevRoundTripMs"] = prevRoundTripMs }
        let data = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    func uploaded(roundTripMs: Int) {
        lock.lock(); prevRoundTripMs = roundTripMs; lock.unlock()
    }

    func finish() {
        disk.async {
            if !self.levels.isEmpty { self.line("level", ["db": self.levels], at: Date()) }
            self.file = nil   // closing the file finishes the m4a; the last texts still reach the log
        }
    }
}

/// Wi-Fi or mobile data, for the test record.
final class NetworkKind: @unchecked Sendable {
    static let shared = NetworkKind()
    private let monitor = NWPathMonitor()
    private var started = false
    private(set) var current = "unknown"

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            self?.current = path.status != .satisfied ? "offline"
                : path.usesInterfaceType(.wifi) ? "wifi"
                : path.usesInterfaceType(.cellular) ? "cellular" : "other"
        }
        monitor.start(queue: DispatchQueue(label: "khutba.net"))
    }
}
