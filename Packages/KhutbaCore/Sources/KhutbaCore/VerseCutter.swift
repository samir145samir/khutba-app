import Foundation

/// Private test build (translation on the phone): cuts the verses out of what
/// was heard, so that the checked translation stands in their place. Same
/// rules as in the measurement of 31 Dec 2026. Follows one khutbah.
public struct VerseCutter {
    public enum Part: Sendable { case text(String), verses([QuranVerse]) }

    /// The verse replaces the words only if this much of it was said. Else the
    /// words stay and the verse follows.
    static let enough = 0.6

    private let quran: QuranIndex
    private var end: QuranIndex.End?
    private var before = ""
    private var shown = Set<Int>()

    public init(quran: QuranIndex) { self.quran = quran }

    public mutating func parts(_ text: String) -> [Part] {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var own: [Int] = []   // for each word of the search: the token it is from
        for (i, t) in tokens.enumerated() { for _ in ArabicNormalizer.split(t) { own.append(i) } }
        let found = quran.search(text, before: before, last: end)
        end = found.end
        before = (before + " " + text).split(whereSeparator: \.isWhitespace).suffix(12).joined(separator: " ")

        var parts: [Part] = [], at = 0
        func add(_ a: Int, _ b: Int) {
            guard a < b else { return }
            let t = tokens[a..<b].joined(separator: " ")
            guard ArabicNormalizer.split(t).count > 1 || (a == 0 && b == tokens.count) else { return }
            if case .text(let last)? = parts.last { parts[parts.count - 1] = .text(last + " " + t) } else { parts.append(.text(t)) }
        }
        for s in found.spans {
            let first = quran.verseOf[s.p], last = quran.verseOf[s.q - 1]
            func begins(_ k: Int) -> Int { quran.begins[k] }
            func length(_ k: Int) -> Int { begins(k + 1) - begins(k) }
            func heard(_ k: Int) -> Int { min(s.q, begins(k + 1)) - max(s.p, begins(k)) }
            var verses = (first...last).filter { heard($0) >= min(3, length($0)) }
            if verses.isEmpty { verses = [first] }
            let said = Double(verses.reduce(0) { $0 + heard($1) }) / Double(verses.reduce(0) { $0 + length($1) })
            let fresh = verses.filter { !shown.contains($0) }
            let i0 = s.a + max(0, begins(verses[0]) - s.p), i1 = s.b - max(0, s.q - begins(verses[verses.count - 1] + 1))
            guard !own.isEmpty else { continue }
            var a = own[min(max(min(i0, s.b - 1), 0), own.count - 1)]
            let b = own[min(max(max(i1, s.a + 1) - 1, 0), own.count - 1)] + 1
            if a > 0, ["يا", "ويا"].contains(tokens[a - 1]), s.p <= begins(verses[0]) + 1, quran.raw[begins(verses[0])].hasPrefix("يا") { a -= 1 }
            if a < at { continue }
            if said >= Self.enough || fresh.isEmpty { add(at, a) } else { add(at, b) }
            at = b
            if !fresh.isEmpty {
                parts.append(.verses(fresh.map { quran.verses[$0] }))
                shown.formUnion(fresh)
            }
        }
        add(at, tokens.count)
        return parts
    }
}
