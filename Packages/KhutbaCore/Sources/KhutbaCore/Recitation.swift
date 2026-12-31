import Foundation

/// Whether a piece of a Turkish khutbah may hold Arabic: the Turkish recogniser
/// leaves recited verses out, or writes only "Bismillahirrahmanirrahim".
public enum Recitation {
    /// Turkish sermons have about two words a second; well below one, much of
    /// the sound was not understood.
    public static let fewWordsPerSecond = 0.9

    public static func maybe(turkish: String, seconds: Double) -> Bool {
        guard seconds >= 3 else { return false }
        let words = SpeechTrust.words(turkish, .turkish)
        return Double(words.count) / seconds < fewWordsPerSecond
    }
}
