import Foundation

/// A hadith as HadeethEnc.com publishes it: the whole text, never changed.
public struct Hadith: Sendable, Hashable, Identifiable {
    public let id: Int
    /// "Sahih Muslim 2699"
    public let source: String
    public let german: String
}

/// Finds known hadiths in what was heard (German translation of HadeethEnc.com).
/// Better no hit than a wrong one. Same rules as /hadithe/twin.py, which was
/// measured on khutbahs and on 1500 other hadiths.
public struct HadithCutter: Sendable {
    /// said: which parts of the German text were said. Empty: all of it, or not clear.
    public enum Part: Equatable, Sendable { case text(String), hadith(Hadith, arabic: String, said: [Range<Int>]) }

    public static let shared = HadithCutter()
    public static let version = "1.58.0"

    private struct File: Decodable {
        var hadiths: [Entry]
        /// Hadiths without a German text that sound like one of these: "whoever
        /// prays in Ramadan" is not "whoever fasts". They are never shown.
        var silent: [String]
        var weights: [String: Double]
    }
    private struct Entry: Decodable {
        var id: Int; var source, german, arabic: String
        /// Where the quotes are, in words.
        var quotes: [[Int]]
        /// Words a..<b say the same as characters c..<d of the German text.
        var pairs: [[Int]]
    }
    /// hadith: -1 for the ones that are never shown.
    private struct Quote: Sendable { let hadith, start: Int; let words: [String]; let letters: [[Unicode.Scalar]] }
    private struct Gram: Hashable, Sendable { let a, b, c: String }

    private let hadiths: [Hadith], pairs: [[[Int]]], vocabulary: [Set<String>]
    private let quotes: [Quote], weights: [String: Double], index: [Gram: [Int]]

    private init() {
        guard let url = Bundle.module.url(forResource: "hadiths", withExtension: "json"), let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            hadiths = []; pairs = []; vocabulary = []; quotes = []; weights = [:]; index = [:]
            return
        }
        hadiths = file.hadiths.map { Hadith(id: $0.id, source: $0.source, german: $0.german) }
        pairs = file.hadiths.map(\.pairs)
        weights = file.weights
        var quotes: [Quote] = [], vocabulary: [Set<String>] = [], index: [Gram: [Int]] = [:]
        for (n, h) in file.hadiths.enumerated() {
            let words = h.arabic.split(separator: " ").map(String.init)
            vocabulary.append(Set(words))
            for q in h.quotes { quotes.append(Self.quote(n, q[0], Array(words[q[0]..<q[1]]))) }
        }
        for h in file.silent { quotes.append(Self.quote(-1, 0, h.split(separator: " ").map(String.init))) }
        for (n, q) in quotes.enumerated() where q.words.count > 2 {
            for k in 0..<(q.words.count - 2) {
                let g = Gram(a: q.words[k], b: q.words[k + 1], c: q.words[k + 2])
                if index[g]?.last != n { index[g, default: []].append(n) }
            }
        }
        self.quotes = quotes; self.vocabulary = vocabulary; self.index = index
    }

    private static func quote(_ hadith: Int, _ start: Int, _ words: [String]) -> Quote {
        Quote(hadith: hadith, start: start, words: words, letters: words.map { Array($0.unicodeScalars) })
    }

    public var count: Int { hadiths.count }
    public func hadith(_ id: Int) -> Hadith? { hadiths.first { $0.id == id } }

    /// One letter may be heard wrong.
    private static func near(_ x: [Unicode.Scalar], _ y: [Unicode.Scalar]) -> Bool {
        if min(x.count, y.count) < 4 || abs(x.count - y.count) > 1 { return false }
        var i = 0
        while i < min(x.count, y.count), x[i] == y[i] { i += 1 }
        return x.dropFirst(i + 1).elementsEqual(y.dropFirst(i + 1)) || x.dropFirst(i + 1).elementsEqual(y.dropFirst(i)) || x.dropFirst(i).elementsEqual(y.dropFirst(i + 1))
    }

    /// The best run of words that both have in common, with small gaps.
    private static func align(_ w: [[Unicode.Scalar]], _ q: [[Unicode.Scalar]]) -> [(Int, Int)] {
        let n = w.count, m = q.count, row = m + 1
        var score = [Int](repeating: 0, count: (n + 1) * row), way = [UInt8](repeating: 0, count: (n + 1) * row)
        var same = [Bool](repeating: false, count: (n + 1) * row)
        var best = 0, at = (0, 0)
        for i in 1...n {
            for j in 1...m {
                let equal = w[i - 1] == q[j - 1], close = equal || near(w[i - 1], q[j - 1])
                same[i * row + j] = close
                // Ties: the same order as in cut.py.
                var v = score[(i - 1) * row + j - 1] + (equal ? 2 : close ? 1 : -1), b: UInt8 = 1
                if score[(i - 1) * row + j] - 1 > v { v = score[(i - 1) * row + j] - 1; b = 2 }
                if score[i * row + j - 1] - 1 > v { v = score[i * row + j - 1] - 1; b = 3 }
                if v <= 0 { v = 0; b = 0 }
                score[i * row + j] = v; way[i * row + j] = b
                if v > best { best = v; at = (i, j) }
            }
        }
        var pairs: [(Int, Int)] = [], (i, j) = at
        while i > 0, j > 0, way[i * row + j] != 0 {
            switch way[i * row + j] {
            case 1: if same[i * row + j] { pairs.append((i - 1, j - 1)) }; i -= 1; j -= 1
            case 2: i -= 1
            default: j -= 1
            }
        }
        return pairs.reversed()
    }

    private struct Hit {
        let quote: Int, weight: Double, share: Double, pairs: [(Int, Int)], from, to: Int
        let sure: Bool
        /// The same with the words before: how well it fits, and what was said differently.
        let whole: Double, early: Bool, other: Set<Int>
    }

    private struct Silent { let quote: Int, weight: Double, from, to: Int, said: Set<Int> }

    private func sum(_ w: [String], _ q: Quote, _ pairs: [(Int, Int)]) -> Double {
        pairs.reduce(0) { $0 + (weights[w[$1.0]] ?? (weights[q.words[$1.1]] ?? 0)) }
    }

    /// Without "and".
    private static func bare(_ x: String) -> Substring { x.count > 3 && (x.first == "و" || x.first == "ف") ? x.dropFirst() : x[...] }

    /// Words that were said instead of those in the quote. early: among its first.
    private static func clash(_ w: [String], _ q: [String], _ pairs: [(Int, Int)]) -> (early: Bool, at: Set<Int>) {
        var early = false, at = Set<Int>()
        for (x, y) in zip(pairs, pairs.dropFirst()) where y.0 - x.0 > 1 && y.1 - x.1 > 1 {
            guard Set(w[(x.0 + 1)..<y.0].map(bare)).isDisjoint(with: q[(x.1 + 1)..<y.1].map(bare)) else { continue }
            at.formUnion((x.0 + 1)..<y.0)
            if x.1 < 3 { early = true }
        }
        let (a, b) = pairs[0]
        if b > 0, b <= 5, a > 0, !intro.contains(w[a - 1]), bare(w[a - 1]) != bare(q[b - 1]) { early = true; at.insert(a - 1) }
        return (early, at)
    }

    /// All positions are in `t`; `before` only helps to tell what is meant.
    private func hits(_ t: [String], before: [String], quran: QuranIndex) -> [Hit] {
        let w = before + t, o = before.count
        guard t.count > 2 else { return [] }
        var near = Set<Int>()
        for i in 0..<(w.count - 2) { near.formUnion(index[Gram(a: w[i], b: w[i + 1], c: w[i + 2])] ?? []) }
        guard !near.isEmpty else { return [] }
        let letters = w.map { Array($0.unicodeScalars) }, own = Array(letters[o...])
        var found: [Hit] = []
        for n in near where quotes[n].hadith >= 0 {
            let q = quotes[n], pairs = Self.align(own, q.letters)
            guard let first = pairs.first, let last = pairs.last, pairs.count >= min(5, q.words.count) else { continue }
            let weight = sum(t, q, pairs), from = first.0, to = last.0 + 1, share = Double(pairs.count) / Double(q.words.count)
            guard Double(pairs.count) / Double(max(to - from, last.1 + 1 - first.1)) >= 0.6 else { continue }
            let said = o + from == 0 || w[max(0, o + from - 6)..<(o + from)].contains(where: Self.intro.contains)
            var whole = o > 0 ? Self.align(letters, q.letters) : pairs
            if whole.isEmpty || whole[whole.count - 1].0 < o + from || whole[0].0 >= o + to { whole = pairs.map { ($0.0 + o, $0.1) } }
            let begins = whole[0].1 <= 3
            // A few words said by heart are no quote: then somebody must have
            // "said" it, or it is a good part of the hadith.
            let word = o + from > 0 && Self.intro.contains(w[o + from - 1])
            let short = word && pairs.count == q.words.count && pairs.count >= 3 && weight >= 8
            let much = said || weight >= 26
            let usual = weight >= 17.5 && (share >= 0.8 || (much && (share >= 0.5 || begins)))
            let long = weight >= 26 && (said || begins || share >= 0.3)
            let sure = short || usual || long || weight >= 40
            let (early, other) = Self.clash(w, q.words, whole)
            found.append(Hit(quote: n, weight: weight, share: share, pairs: pairs, from: from, to: to, sure: sure,
                             whole: sum(w, q, whole), early: early, other: other))
        }
        guard found.contains(where: \.sure) else { return [] }
        var silent: [Silent] = []
        for n in near where quotes[n].hadith < 0 {
            let pairs = Self.align(letters, quotes[n].letters)
            guard pairs.count >= 4 else { continue }
            silent.append(Silent(quote: n, weight: sum(w, quotes[n], pairs), from: pairs[0].0 - o, to: pairs[pairs.count - 1].0 + 1 - o, said: Set(pairs.map { $0.0 })))
        }
        found.sort { ($1.weight, $1.share, $0.quote) < ($0.weight, $0.share, $1.quote) }
        var used = Set<Int>(), out: [Hit] = []
        for h in found where h.sure && used.isDisjoint(with: h.from..<h.to) {
            let mine = quotes[h.quote].hadith
            if h.weight < 17.5, out.contains(where: { quotes[$0.quote].hadith == mine }) { continue }
            // The same words in several hadiths: nobody knows which one is meant.
            if h.share < 0.6 && h.weight < 40, found.contains(where: { r in
                quotes[r.quote].hadith != mine && r.weight >= h.weight * 0.9 && r.from < h.to && r.to > h.from && !twins(mine, r.quote)
            }) { continue }
            // One without a German text fits as well or better.
            if silent.contains(where: { s in
                guard s.from < h.to, s.to > h.from, s.weight >= h.whole * 0.9 else { return false }
                if h.early { return true }
                let alike = twins(mine, s.quote)
                if !alike && h.share < 0.6 { return true }
                guard s.weight > h.whole * 1.02 else { return false }
                return !(alike && h.share >= 0.6) || !h.other.isDisjoint(with: s.said)
            }) { continue }
            // A verse of the Quran: it has its own box.
            if quran.find(t[h.from..<h.to].joined(separator: " ")).share > 0.5 { continue }
            used.formUnion(h.from..<h.to)
            out.append(h)
        }
        return out.sorted { $0.from < $1.from }
    }

    private func twins(_ hadith: Int, _ quote: Int) -> Bool {
        let q = quotes[quote], x = vocabulary[hadith], y = q.hadith < 0 ? Set(q.words) : vocabulary[q.hadith]
        return Double(x.intersection(y).count) >= 0.6 * Double(min(x.count, y.count))
    }

    /// Before these words the imam's own sentence ends.
    private static let intro: Set<String> = ["قال", "فقال", "وقال", "قالت", "يقول", "ويقول", "يقل", "قوله", "وسلم", "انه", "انها", "بقوله", "قولا", "حديث", "الحديث", "لبلال", "القايل"]

    /// before: what was said just before, as far as it is known.
    public func parts(_ text: String, before: String = "", quran: QuranIndex = .shared) -> [Part] {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var w: [String] = [], own: [Int] = []
        for (i, t) in tokens.enumerated() { for x in ArabicNormalizer.split(t) { w.append(x); own.append(i) } }
        var out: [Part] = [], at = 0   // tokens
        func rest(_ b: Int) {
            guard at < b else { return }
            let t = tokens[at..<b].joined(separator: " ")
            if !ArabicNormalizer.split(t).isEmpty { out.append(.text(t)) }
        }
        func ends(_ token: Int) -> Bool { ".؟!؛:،»".contains(tokens[token].last ?? " ") }
        for h in hits(w, before: Array(ArabicNormalizer.split(before).suffix(40)), quran: quran) {
            let q = quotes[h.quote]
            // Its first and last words were heard differently: they belong to it all the same.
            var a = h.from, b = h.to, missing = h.pairs[0].1
            if missing == 0, a > 0, w[a - 1] == "لا", q.words[0].hasPrefix("ل") { a -= 1 }   // "لتتبعن" heard as "لا تتبعن"
            if missing <= 3 { while missing > 0, a > 0, !ends(own[a - 1]), !Self.intro.contains(w[a - 1]) {
                a -= 1
                missing = (0..<missing).last { q.words[$0] == w[a] } ?? missing - 1
            } }
            var left = q.words.count - 1 - h.pairs[h.pairs.count - 1].1
            if left <= 2 { while left > 0, b < w.count, !ends(own[b - 1]) { b += 1; left -= 1 } }
            let from = own[a], to = own[b - 1] + 1
            guard from >= at else { continue }
            rest(from)
            let said = Set(h.pairs.map { q.start + $0.1 })
            out.append(.hadith(hadiths[q.hadith], arabic: tokens[from..<to].joined(separator: " "), said: h.share > 0.85 && quoteIsAll(q) ? [] : marks(q.hadith, said)))
            at = to
        }
        rest(tokens.count)
        return out
    }

    /// Nothing else is quoted in this hadith: then there is nothing to mark.
    private func quoteIsAll(_ q: Quote) -> Bool { quotes.lazy.filter { $0.hadith == q.hadith }.prefix(2).count == 1 }

    /// The German for what was said. Only whole parts, and only if all that was said has a place.
    private func marks(_ hadith: Int, _ said: Set<Int>) -> [Range<Int>] {
        var out: [Range<Int>] = [], placed = 0
        for p in pairs[hadith] {
            let heard = (p[0]..<p[1]).filter(said.contains).count
            guard heard > 0, Double(heard) >= 0.5 * Double(p[1] - p[0]) else { continue }
            placed += heard
            if let last = out.last, p[2] - last.upperBound <= 3 { out[out.count - 1] = last.lowerBound..<p[3] } else { out.append(p[2]..<p[3]) }
        }
        return Double(placed) >= 0.7 * Double(said.count) ? out : []
    }
}
