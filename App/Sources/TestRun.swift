import AVFoundation
import Network
import os
import UIKit

/// Test run (Settings › Advanced): while recording, the phone sends its own
/// measurements with every audio chunk and keeps the recording, so a test can
/// be followed live on openkhutbah.com/admin/test/CODE and analysed afterwards.
final class TestRun: @unchecked Sendable {

    static var enabled: Bool { UserDefaults.standard.bool(forKey: "testRun") }

    /// The recording of the last test run (what was sent to the server).
    static var lastRecording: URL? {
        guard let name = UserDefaults.standard.string(forKey: "testRunLastFile") else { return nil }
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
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
    private var file: AVAudioFile?
    private var seq = 0
    private var prevRoundTripMs: Int?

    init() {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = "Testlauf_\(f.string(from: Date())).m4a"
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000,
        ]
        file = try? AVAudioFile(forWriting: Self.folder.appendingPathComponent(name), settings: settings,
                                commonFormat: .pcmFormatFloat32, interleaved: false)
        if file != nil { UserDefaults.standard.set(name, forKey: "testRunLastFile") }
        DispatchQueue.main.async { UIDevice.current.isBatteryMonitoringEnabled = true }
        NetworkKind.shared.start()
    }

    /// Keeps the chunk in the test recording.
    func write(_ samples: [Float]) {
        lock.lock(); defer { lock.unlock() }
        guard let file, !samples.isEmpty,
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        try? file.write(from: buf)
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
        lock.lock(); file = nil; lock.unlock()   // closing the file finishes the m4a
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
