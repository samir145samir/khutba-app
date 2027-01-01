import Foundation

/// Private test build (translation on the phone): cuts the verses out of what
/// was heard, so that the checked translation stands in their place. Same
/// rules as in the measurement of 31 Dec 2026, but a verse that is said again
/// is shown again (it vanished before). Follows one khutbah.
public struct VerseCutter {
    /// partly: less than `enough` of them was said, the box shows more than that.
    public enum Part: Sendable { case text(String), verses([QuranVerse], partly: Bool) }

    /// The verse replaces the words only if this much of it was said. Else the
    /// words stay and the verse follows.
    static let enough = 0.6

    private let quran: QuranIndex
    private var end: QuranIndex.End?
    private var before = ""
    private var shown = Set<Int>()
    /// The word of the Quran after the last one that was said.
    private var saidUpTo = -99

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
        func ends(_ token: Int) -> Bool { ".؟!؛:،»".contains(tokens[token].last ?? " ") }
        for s in found.spans {
            let first = quran.verseOf[s.p], last = quran.verseOf[s.q - 1]
            func begins(_ k: Int) -> Int { quran.begins[k] }
            func length(_ k: Int) -> Int { begins(k + 1) - begins(k) }
            func heard(_ k: Int) -> Int { min(s.q, begins(k + 1)) - max(s.p, begins(k)) }
            var verses = (first...last).filter { heard($0) >= min(3, length($0)) }
            if verses.isEmpty { verses = [first] }
            let said = Double(verses.reduce(0) { $0 + heard($1) }) / Double(verses.reduce(0) { $0 + length($1) })
            // The rest of a verse that is on the screen already is not shown twice.
            // The same verse from its beginning is a repetition: the imam wants it heard.
            let goesOn = s.p >= saidUpTo - 2 && s.p <= saidUpTo + 4
            let fresh = goesOn ? verses.filter { !shown.contains($0) } : said >= Self.enough ? verses : verses.filter { !shown.contains($0) }
            // One or two words of the verse before or after: they are no sentence of
            // their own if nothing else belongs to them. If the imam goes on with it,
            // the verse comes in the next part.
            let early = max(0, begins(verses[0]) - s.p), late = max(0, s.q - begins(verses[verses.count - 1] + 1))
            guard !own.isEmpty, s.a < own.count else { continue }
            let alone = s.a == 0 || ends(own[s.a - 1]), over = s.b >= own.count || ends(own[s.b - 1])
            let i0 = s.a + (early <= 2 && alone ? 0 : early), i1 = s.b - (late <= 2 && over ? 0 : late)
            var a = own[min(max(min(i0, s.b - 1), 0), own.count - 1)]
            let b = own[min(max(max(i1, s.a + 1) - 1, 0), own.count - 1)] + 1
            if a > 0, ["يا", "ويا"].contains(tokens[a - 1]), s.p <= begins(verses[0]) + 1, quran.raw[begins(verses[0])].hasPrefix("يا") { a -= 1 }
            if a < at { continue }
            saidUpTo = s.q
            // A few words of a verse that was shown before: they are translated.
            if fresh.isEmpty && !goesOn { saidUpTo = -99; continue }
            if said >= Self.enough || fresh.isEmpty { add(at, a) } else { add(at, b) }
            at = b
            if !fresh.isEmpty {
                parts.append(.verses(fresh.map { quran.verses[$0] }, partly: said < Self.enough))
                shown.formUnion(fresh)
            }
        }
        add(at, tokens.count)
        return parts
    }
}
