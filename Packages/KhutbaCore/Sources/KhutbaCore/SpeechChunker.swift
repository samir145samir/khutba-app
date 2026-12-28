import Foundation

/// Cuts a continuous 16 kHz mono stream into chunks at natural pauses.
/// Chunks are at least `minSeconds` long (the transcription API bills a
/// 10 s minimum) and at most `maxSeconds` (to keep the delay short).
/// Silence-only chunks are dropped so they cost nothing.
public final class SpeechChunker {

    public let sampleRate: Double
    public var minSeconds: Double = 10
    public var maxSeconds: Double = 22
    /// Pause length that ends a chunk once the minimum is reached. (Shorter
    /// chunks come sooner but tear more sentences apart: backend/lab/joins.mjs.)
    public var pauseSeconds: Double = 0.6
    /// Nobody pauses for `maxSeconds`: then the cut goes to the quietest place
    /// of the last seconds, not through the middle of a word.
    public var lookBack: Double = 8
    /// Below this there is only the microphone's own noise. Speech from a TV or
    /// a far loudspeaker can be as quiet as 0.001: with a limit of 0.004 whole
    /// minutes of it were taken for silence.
    public static let quietestVoice: Float = 0.0004
    /// Frame size for the level measurement.
    public let frameSize: Int

    private var buffer: [Float] = []
    private var silentRun = 0
    private var voicedFrames = 0
    /// Loudness of every frame in `buffer`, and whether somebody spoke.
    private var frames: [(rms: Float, voiced: Bool)] = []
    /// Levels of the last ~3 s; the quietest tenth is the background noise.
    private var recentLevels: [Float] = []
    private var pendingFrame: [Float] = []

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

    /// Seconds since the last cut; 0 while nobody has spoken for a second.
    public var unfinishedSeconds: Double { voicedFrames >= 33 ? Double(buffer.count) / sampleRate : 0 }
    /// The sound since the last cut.
    public var unfinished: [Float] { buffer }

    /// Returns what is left (call when recording stops).
    public func flush() -> [Float]? {
        buffer.append(contentsOf: pendingFrame)
        pendingFrame = []
        defer { reset() }
        return voicedFrames >= 10 ? buffer : nil // at least ~0.3 s of speech
    }

    public func reset() {
        buffer = []
        frames = []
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
        let voiced = rms > max(noise * 2, Self.quietestVoice)

        buffer.append(contentsOf: frame)
        frames.append((rms, voiced))
        if voiced { voicedFrames += 1; silentRun = 0 } else { silentRun += 1 }

        let seconds = Double(buffer.count) / sampleRate

        // Long stretch of pure silence: drop it instead of sending it.
        if voicedFrames == 0 && seconds > 2 {
            buffer.removeFirst(buffer.count - frameSize * 10)
            frames.removeFirst(frames.count - 10)
            return nil
        }
        if seconds >= minSeconds && silentRun >= Int(pauseSeconds / 0.03) { return cut(at: frames.count) }
        return seconds >= maxSeconds ? cut(at: quietest()) : nil
    }

    /// Everything before this frame is a chunk, the rest stays.
    private func cut(at frame: Int) -> [Float]? {
        let chunk = Array(buffer.prefix(frame * frameSize))
        let hadSpeech = frames.prefix(frame).lazy.filter(\.voiced).count >= 10
        buffer.removeFirst(chunk.count)
        frames.removeFirst(frame)
        voicedFrames = frames.lazy.filter(\.voiced).count
        silentRun = 0
        return hadSpeech ? chunk : nil
    }

    /// The quietest quarter of a second in the last seconds, and in it the
    /// quietest moment (between fast words the dip is shorter than that).
    private func quietest() -> Int {
        let from = max(1, frames.count - Int(lookBack / 0.03))
        guard from + 8 < frames.count else { return frames.count }
        func quiet(_ width: Int, _ range: Range<Int>) -> Int {
            var best = range.lowerBound, least = Float.infinity
            for i in range.lowerBound...(range.upperBound - width) {
                let sum = frames[i..<i + width].reduce(Float(0)) { $0 + $1.rms }
                if sum < least { least = sum; best = i }
            }
            return best
        }
        let pause = quiet(8, from..<frames.count)
        return quiet(2, pause..<pause + 8) + 1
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
