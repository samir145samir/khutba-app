import Foundation

/// Makes quiet sound louder before it is written. The phone records without any
/// processing (AudioCapture), so an imam far away arrives at 0.002 to 0.01,
/// and TinyASR leaves words out of quiet sound that it writes when it is louder.
/// Only for the recogniser: what is kept, sent or measured stays as it was.
public enum SoundLevel {

    /// Where loud speech should be (the loudest tenth of all frames).
    public static let target: Float = 0.1
    /// More would only make the microphone's own noise loud.
    public static let most: Float = 40
    static let frame = 480   // 30 ms, as in SpeechChunker

    /// Never makes anything quieter.
    public static func raised(_ samples: [Float]) -> [Float] {
        let gain = Self.gain(samples)
        guard gain > 1 else { return samples }
        return samples.map { min(max($0 * gain, -1), 1) }
    }

    static func gain(_ samples: [Float]) -> Float {
        var levels: [Float] = []
        levels.reserveCapacity(samples.count / frame)
        for start in stride(from: 0, through: samples.count - frame, by: frame) {
            var sum: Float = 0
            for i in start..<start + frame { sum += samples[i] * samples[i] }
            levels.append((sum / Float(frame)).squareRoot())
        }
        guard !levels.isEmpty else { return 1 }
        // A single knock on the phone must not decide for the whole piece.
        let loud = levels.sorted()[(levels.count - 1) * 9 / 10]
        guard loud.isFinite, loud > 0 else { return 1 }
        return min(max(target / loud, 1), most)
    }
}
