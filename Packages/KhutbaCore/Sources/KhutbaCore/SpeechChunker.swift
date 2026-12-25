import Foundation

/// Cuts a continuous 16 kHz mono stream into chunks at natural pauses.
/// Chunks are at least `minSeconds` long (the transcription API bills a
/// 10 s minimum) and at most `maxSeconds` (to keep the delay short).
/// An imam who speaks on without a pause is cut at his longest short breath
/// shortly before the maximum, not in the middle of a word: a sentence torn
/// apart there loses its meaning in the translation.
/// Silence-only chunks are dropped so they cost nothing.
public final class SpeechChunker {

    public let sampleRate: Double
    public var minSeconds: Double = 10
    public var maxSeconds: Double = 22
    /// Pause length that ends a chunk once the minimum is reached.
    public var pauseSeconds: Double = 0.6
    /// Without such a pause: how far back from the maximum a breath is looked for.
    public var lookBackSeconds: Double = 6
    /// Frame size for the level measurement.
    public let frameSize: Int

    private var buffer: [Float] = []
    /// Speech or not, for every frame in `buffer`.
    private var voicedFlags: [Bool] = []
    private var silentRun = 0
    private var voicedFrames = 0
    /// Levels of the last ~3 s; the quietest tenth is the background noise.
    private var recentLevels: [Float] = []
    private var pendingFrame: [Float] = []

    /// Seconds of sound that wait for the next chunk: the last chunk ended this
    /// long before the newest sample.
    public var waitingSeconds: Double { Double(buffer.count + pendingFrame.count) / sampleRate }

    /// Last measured level in 0...1, for the on-screen meter.
    public private(set) var level: Float = 0

    public init(sampleRate: Double = 16_000) {
        self.sampleRate = sampleRate
        self.frameSize = Int(sampleRate * 0.03) // 30 ms
    }

    /// Feeds samples; returns finished chunks (usually none or one).
    public func append(_ samples: [Float]) -> [[Float]] {
        var finished: [[Float]] = []
        pendingFrame.append(contentsOf: samples)
        while pendingFrame.count >= frameSize {
            let frame = Array(pendingFrame.prefix(frameSize))
            pendingFrame.removeFirst(frameSize)
            if let chunk = process(frame) { finished.append(chunk) }
        }
        return finished
    }

    /// Returns what is left (call when recording stops).
    public func flush() -> [Float]? {
        buffer.append(contentsOf: pendingFrame)
        pendingFrame = []
        defer { reset() }
        return voicedFrames >= 10 ? buffer : nil // at least ~0.3 s of speech
    }

    public func reset() {
        buffer = []
        voicedFlags = []
        silentRun = 0
        voicedFrames = 0
        pendingFrame = []
    }

    private func process(_ frame: [Float]) -> [Float]? {
        var sum: Float = 0
        for s in frame { sum += s * s }
        let rms = (sum / Float(frame.count)).squareRoot()
        level = min(1, rms * 12)

        // Background noise = quietest tenth of the last ~3 s. Speech always has
        // short dips between words, so this never drifts up to the speech level
        // (an adaptive average did, and then dropped minutes of real speech).
        recentLevels.append(rms)
        if recentLevels.count > 100 { recentLevels.removeFirst() }
        let noise: Float
        if recentLevels.count > 10 {
            let sorted = recentLevels.sorted()
            noise = sorted[sorted.count / 10]
        } else {
            noise = rms
        }
        let voiced = rms > max(noise * 2, 0.004)

        buffer.append(contentsOf: frame)
        voicedFlags.append(voiced)
        if voiced { voicedFrames += 1; silentRun = 0 } else { silentRun += 1 }

        let seconds = Double(buffer.count) / sampleRate
        let pauseFrames = Int(pauseSeconds / 0.03)

        // Long stretch of pure silence: drop it instead of sending it.
        if voicedFrames == 0 && seconds > 2 {
            buffer.removeFirst(buffer.count - frameSize * 10)
            voicedFlags.removeFirst(voicedFlags.count - 10)
            return nil
        }
        let atPause = silentRun >= pauseFrames
        if (seconds >= minSeconds && atPause) || seconds >= maxSeconds {
            let frames = atPause ? voicedFlags.count : breath() ?? voicedFlags.count
            let chunk = Array(buffer.prefix(frames * frameSize))
            let hadSpeech = voicedFlags.prefix(frames).filter { $0 }.count >= 10
            buffer.removeFirst(chunk.count)
            voicedFlags.removeFirst(frames)
            voicedFrames = voicedFlags.filter { $0 }.count
            silentRun = voicedFlags.reversed().prefix { !$0 }.count
            return hadSpeech ? chunk : nil
        }
        return nil
    }

    /// The middle of the longest quiet stretch (at least 90 ms) in the last
    /// `lookBackSeconds`, as a number of frames; of equal ones the latest.
    private func breath() -> Int? {
        var best = 2, at: Int?, run = 0
        for i in max(0, voicedFlags.count - Int(lookBackSeconds / 0.03))..<voicedFlags.count {
            run = voicedFlags[i] ? 0 : run + 1
            if run > 2 && run >= best { best = run; at = i + 1 - run / 2 }
        }
        return at
    }
}

public enum WAVEncoder {
    /// 16-bit PCM mono WAV.
    public static func encode(_ samples: [Float], sampleRate: Int = 16_000) -> Data {
        var data = Data()
        let byteCount = samples.count * 2
        func u32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        data.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(UInt32(byteCount))
        var pcm = [Int16](repeating: 0, count: samples.count)
        for (i, s) in samples.enumerated() {
            pcm[i] = Int16(max(-1, min(1, s)) * 32767)
        }
        pcm.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }
}
