import Foundation

/// The khutbah is over when the imam says "wa aqimi s-salah" and the iqama is
/// called. Nearly every Arabic khutbah ends with these words (101 of 104 texts
/// looked at), but they are also in verses and hadiths in the middle of it.
public enum PrayerStart {

    public enum Sign: Equatable, Sendable {
        /// The iqama: the prayer begins.
        case iqama
        /// Only the imam's words, and nothing after them yet.
        case words
        /// The words, and then the khutbah went on.
        case spokenOn
    }

    /// So long the person can still say no. New text can take 20 seconds, so
    /// the app itself notices in time that the imam goes on.
    public static let countdown: TimeInterval = 20
    /// Not at the beginning of a recording: there the call to prayer is heard.
    public static let earliest: TimeInterval = 3 * 60
    /// After "No": until then the same words are out of sight.
    public static let rest: TimeInterval = 10 * 60

    private static let prayer = "الصلاه"
    /// As the phone writes "aqim", right and misheard, with and without "wa".
    private static let commands: Set<String> = Set(["اقم", "اقيموا", "اقموا", "اقيم"].flatMap { [$0, "و" + $0, "ف" + $0] })
    /// Before a verse or a hadith with the same words.
    private static let quoting: Set<String> = ["بلال", "بني", "ان", "وان", "قال", "وقال", "فقال", "يقول", "تعالي", "بقوله", "قوله", "لموذنه"]
    /// What an imam may add while the rows form.
    private static let polite: Set<String> = ["الله", "يرحمكم", "رحمكم", "يرحمكموا", "اثابكم", "استووا", "واستووا", "سووا", "صفوفكم",
                                              "اعتدلوا", "واعتدلوا", "تراصوا", "وتراصوا"]

    /// `text`: the newest sentences, with the words still waiting.
    public static func sign(in text: String) -> Sign? {
        let w = Array(ArabicNormalizer.words(text).suffix(60))
        func has(_ line: [String], at i: Int) -> Bool { i >= 0 && i + line.count <= w.count && Array(w[i..<(i + line.count)]) == line }

        // Said in no other place, not even in the call to prayer.
        if w.indices.contains(where: { has(["قد", "قامت", prayer], at: $0) }) { return .iqama }

        // "Aqimi s-salah" misheard (1 Jan 2027: "the end of the prayer"), but the iqama follows at once.
        let takbir = ["الله", "اكبر"]
        if !w.contains("حي"), w.indices.contains(where: {
            w[$0] == prayer && $0 > 0 && w[$0 - 1] != "علي" && has(takbir + takbir + ["اشهد"], at: $0 + 1)
        }) { return .iqama }

        guard let i = w.indices.last(where: { commands.contains(w[$0]) && has([prayer], at: $0 + 1) }) else { return nil }
        if i > 0, quoting.contains(w[i - 1]) { return nil }
        if has(takbir, at: i + 2) { return .iqama }
        let after = w[(i + 2)...].filter { !polite.contains($0) }
        return after.isEmpty ? .words : after.count >= 3 ? .spokenOn : nil
    }
}
