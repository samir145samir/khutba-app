import Foundation

/// Arabic in the middle of a Turkish khutbah. The Turkish recogniser leaves
/// recited verses out, so they show as time without a word. The Arabic one
/// hears these gaps again, and only what is found in the Quran is shown.
public enum Recitation {
    /// `upto`: where the word ends in the text (UTF-8).
    public struct Word: Equatable, Sendable {
        public let start, end: Double
        public let upto: Int
        public init(start: Double, end: Double, upto: Int) { self.start = start; self.end = end; self.upto = upto }
    }

    /// Seconds within the piece. `after`: how many words come before it.
    public struct Gap: Equatable, Sendable {
        public let from, to: Double
        public let after: Int
        /// It reaches the beginning or the end of the piece: a recitation can
        /// come from the piece before, or go on in the next one.
        public let first, last: Bool
    }

    /// Shorter ones are pauses. At the edge of a piece the rest of the gap can
    /// be in the piece next to it.
    static let least = 3.0, leastAtEdge = 2.0, margin = 0.2

    public static func gaps(_ words: [Word], seconds: Double) -> [Gap] {
        let begins = [0] + words.map(\.end), ends = words.map(\.start) + [seconds]
        return zip(begins, ends).enumerated().compactMap { i, g in
            let edge = i == 0 || i == words.count
            guard g.1 - g.0 >= (edge && !words.isEmpty ? leastAtEdge : least) else { return nil }
            return Gap(from: max(0, g.0 - margin), to: min(seconds, g.1 + margin), after: i, first: i == 0, last: i == words.count)
        }
    }

    /// Follows one recitation over several pieces: each part is searched
    /// together with those before it, every verse comes once.
    public struct Follower {
        private var heard: [String] = []
        private var shown = Set<Int>()
        /// The gap before reached the end of its piece.
        private var open = false
        private let quran: QuranIndex

        public init(quran: QuranIndex) { self.quran = quran }

        /// The verses that `arabic`, heard in `gap`, adds.
        public mutating func add(_ arabic: String, _ gap: Gap) -> [QuranVerse] {
            if !(open && gap.first) { stop() }
            open = gap.last
            guard !ArabicNormalizer.words(arabic).isEmpty else { return [] }
            heard = Array((heard + [arabic]).suffix(4))
            let new = quran.match(heard.joined(separator: " ")).filter { !shown.contains($0.number) }
            shown.formUnion(new.map(\.number))
            return new
        }

        /// Turkish was spoken, or a piece was left out.
        public mutating func stop() { heard = []; shown = []; open = false }
    }

    /// The piece in parts: Turkish, then the verses recited after it, and so on.
    public struct Part: Equatable, Sendable {
        public let text: String
        public let verses: [String]
        /// Where it ends, in seconds.
        public let to: Double
    }

    public static func parts(text: String, words: [Word], seconds: Double, found: [(gap: Gap, verses: [QuranVerse])]) -> [Part] {
        let bytes = Array(text.utf8)
        func between(_ a: Int, _ b: Int) -> String {
            let from = a == 0 ? 0 : words[a - 1].upto, to = b == 0 ? 0 : b == words.count ? bytes.count : words[b - 1].upto
            return String(decoding: bytes[min(from, bytes.count)..<max(min(from, bytes.count), min(to, bytes.count))], as: UTF8.self).trimmingCharacters(in: .whitespaces)
        }
        var out: [Part] = [], word = 0
        for (gap, verses) in found where !verses.isEmpty {
            out.append(Part(text: between(word, gap.after), verses: verses.map { "\($0.surah):\($0.ayah)" }, to: gap.last ? seconds : gap.to))
            word = gap.after
        }
        if out.isEmpty || word < words.count { out.append(Part(text: out.isEmpty ? text : between(word, words.count), verses: [], to: seconds)) }
        return out
    }
}
