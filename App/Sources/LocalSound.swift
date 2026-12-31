import AVFoundation

// Private test build, never for main: keeps what the microphone heard, on this iPhone
// only, so that the same khutbah can be translated again and compared.

/// Writes a WAV file while the khutbah runs. Its header is brought up to date every
/// few seconds, so the file can be played even if the app is closed in the middle.
/// Has a queue of its own: a slow disk holds back neither listening nor translating.
final class LocalSound: @unchecked Sendable {
    static var wanted: Bool { UserDefaults.standard.object(forKey: "localSound") as? Bool ?? true }
    private static let rate = 16_000

    private let queue = DispatchQueue(label: "khutba.tape", qos: .utility)
    private let begun = ProcessInfo.processInfo.systemUptime
    private var file: FileHandle?
    private var written = 0        // samples
    private var saidUpTo = 0       // as far as the header knows
    /// The disk is full or the like. Told once.
    private let broken: @Sendable () -> Void

    /// nil: no room, or the file cannot be made. Two hours need 230 MB.
    init?(_ url: URL, broken: @escaping @Sendable () -> Void) {
        self.broken = broken
        let folder = url.deletingLastPathComponent()
        let room = (try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        if let room, room < 600_000_000 { return nil }
        guard FileManager.default.createFile(atPath: url.path, contents: Self.header(0)), let file = try? FileHandle(forWritingTo: url) else { return nil }
        var here = url, values = URLResourceValues()
        values.isExcludedFromBackup = true   // stays on this iPhone
        try? here.setResourceValues(values)
        _ = try? file.seekToEnd()
        self.file = file
    }

    func add(_ samples: [Float]) {
        let at = ProcessInfo.processInfo.systemUptime - begun
        queue.async {
            guard self.file != nil else { return }
            // A call took the microphone: silence, so that the times still fit the text.
            let gap = Int(at * Double(Self.rate)) - samples.count - self.written
            if gap > Self.rate { self.write([Int16](repeating: 0, count: gap)) }
            self.write(samples.map { $0.isFinite ? Int16(max(-1, min(1, $0)) * 32_767) : 0 })
            if self.written - self.saidUpTo > 5 * Self.rate { self.update() }
        }
    }

    func finish() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                self.update()
                try? self.file?.close()
                self.file = nil
                done.resume()
            }
        }
    }

    private func write(_ samples: [Int16]) {
        guard let file else { return }
        do {
            try file.write(contentsOf: samples.withUnsafeBytes { Data($0) })
            written += samples.count
        } catch {
            update()
            try? file.close()
            self.file = nil
            broken()
        }
    }

    private func update() {
        guard let file else { return }
        do {
            try file.seek(toOffset: 0)
            try file.write(contentsOf: Self.header(written))
            _ = try file.seekToEnd()
            saidUpTo = written
        } catch { _ = try? file.seekToEnd() }
    }

    /// 16 bit, one channel.
    static func header(_ samples: Int) -> Data {
        var d = Data()
        func add<T: FixedWidthInteger>(_ x: T) { withUnsafeBytes(of: x.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples * 2)
        d.append(contentsOf: Array("RIFF".utf8)); add(bytes + 36); d.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate * 2)); add(UInt16(2)); add(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); add(bytes)
        return d
    }

    // MARK: Afterwards

    /// The same as .m4a, a fifth of the size, to be shared. The WAV goes only once
    /// the small file was read back and has its full length.
    static func pack(_ wav: URL) {
        let small = FileManager.default.temporaryDirectory.appendingPathComponent(wav.deletingPathExtension().lastPathComponent + ".m4a")
        try? FileManager.default.removeItem(at: small)
        guard let length = try? convert(wav, small), length > 0,
              let check = try? AVAudioFile(forReading: small), Double(check.length) / check.processingFormat.sampleRate >= Double(length) / Double(rate) - 1 else {
            try? FileManager.default.removeItem(at: small)
            return   // the WAV stays and is shared as it is
        }
        var to = wav.deletingPathExtension().appendingPathExtension("m4a")
        // Deleted meanwhile: then the small one goes too.
        guard FileManager.default.fileExists(atPath: wav.path) else { try? FileManager.default.removeItem(at: small); return }
        try? FileManager.default.removeItem(at: to)
        guard (try? FileManager.default.moveItem(at: small, to: to)) != nil else { return }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? to.setResourceValues(values)
        try? FileManager.default.removeItem(at: wav)
    }

    /// The written file is complete once this has returned.
    private static func convert(_ wav: URL, _ small: URL) throws -> AVAudioFramePosition {
        let from = try AVAudioFile(forReading: wav)
        let to = try AVAudioFile(forWriting: small, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: from.processingFormat, frameCapacity: 16_000) else { return 0 }
        while from.framePosition < from.length {
            try from.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try to.write(from: buffer)
        }
        return from.length
    }
}
