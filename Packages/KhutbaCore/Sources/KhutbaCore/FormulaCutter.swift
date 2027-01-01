import Foundation

/// Private test build (translation on the phone): sentences that are said the
/// same way in nearly every khutbah (call to prayer, testimony of faith, known
/// supplications) get a fixed German translation instead of one by the model.
/// Better no hit than a wrong one: a formula counts only as a whole, and only
/// if a new sentence begins after it.
public struct FormulaCutter: Sendable {
    public enum Part: Equatable, Sendable { case text(String), fixed(arabic: String, german: String) }

    public static let shared = FormulaCutter()

    private struct Entry: Decodable { var ar, de: String; var how: String? }
    private struct Word: Sendable { var ways: [String]; var optional: Bool }
    private struct Formula: Sendable {
        var words: [Word], german: String
        /// free: words may stand before it ("the Prophet said").
        /// alone: only between sentences or other formulas.
        var free, alone: Bool
        /// One letter of a long formula may be heard wrong.
        var slack: Bool
    }

    private let formulas: [Formula]
    private static let starts: Set<String> = ["اللهم", "اما", "يا", "ايها", "ايا", "عباد", "ان", "من", "الا", "ثم", "اشهد", "حي", "الله", "لا", "اقول"]

    private init() {
        guard let url = Bundle.module.url(forResource: "formulas", withExtension: "json"), let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { formulas = []; return }
        formulas = list.map { e in
            let words = e.ar.split(separator: " ").map { w -> Word in
                let optional = w.hasSuffix("?")
                return Word(ways: (optional ? w.dropLast() : w).split(separator: "|").flatMap { ArabicNormalizer.split(String($0)) }, optional: optional)
            }
            return Formula(words: words, german: e.de, free: e.how == "free", alone: e.how == "alone", slack: words.filter { !$0.optional }.count >= 6)
        }
    }

    var count: Int { formulas.count }

    private static func near(_ x: String, _ y: String) -> Bool {
        let a = Array(x), b = Array(y)
        if min(a.count, b.count) < 5 || abs(a.count - b.count) > 1 { return false }
        var i = 0
        while i < min(a.count, b.count), a[i] == b[i] { i += 1 }
        return a.dropFirst(i + 1).elementsEqual(b.dropFirst(i + 1)) || a.dropFirst(i + 1).elementsEqual(b.dropFirst(i)) || a.dropFirst(i).elementsEqual(b.dropFirst(i + 1))
    }

    /// The word after the formula, if it stands at i.
    private static func match(_ p: ArraySlice<Word>, _ w: [String], _ i: Int, _ slack: Bool) -> Int? {
        guard let first = p.first else { return i }
        if i < w.count {
            if first.ways.contains(w[i]) {
                if let end = match(p.dropFirst(), w, i + 1, slack) { return end }
            } else if slack, first.ways.contains(where: { near($0, w[i]) }), let end = match(p.dropFirst(), w, i + 1, false) { return end }
        }
        return first.optional ? match(p.dropFirst(), w, i, slack) : nil
    }

    public func parts(_ text: String) -> [Part] {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var w: [String] = [], own: [Int] = []
        for (i, t) in tokens.enumerated() { for x in ArabicNormalizer.split(t) { w.append(x); own.append(i) } }
        guard !w.isEmpty else { return tokens.isEmpty ? [] : [.text(tokens.joined(separator: " "))] }

        func edge(_ i: Int) -> Bool { i <= 0 || i >= w.count || own[i] != own[i - 1] }
        func stop(_ i: Int) -> Bool { i <= 0 || i >= w.count || (own[i] != own[i - 1] && ".،؟!؛:»«".contains(tokens[own[i - 1]].last ?? " ")) }
        // Longest first.
        let hits: [[(end: Int, formula: Formula)]] = w.indices.map { i in
            guard edge(i) else { return [] }
            return formulas.enumerated().compactMap { n, f -> (Int, Int, Formula)? in
                guard let end = Self.match(f.words[...], w, i, f.slack), end > i, edge(end) else { return nil }
                return (end, n, f)
            }.sorted { ($1.0, $0.1) < ($0.0, $1.1) }.map { (end: $0.0, formula: $0.2) }
        }

        var out: [Part] = [], at = 0, i = 0, before = false
        func piece(_ a: Int, _ b: Int) -> String { tokens[own[a]...own[b - 1]].joined(separator: " ") }
        func rest(_ b: Int) { if at < b { out.append(.text(piece(at, b))) } }
        while i < w.count {
            let hit = hits[i].first { end, f in
                var left = stop(i) || (before && at == i), right = stop(end) || !hits[end].isEmpty
                if !f.alone {
                    left = left || f.free || w[i].hasPrefix("و") || w[i] == "اللهم"
                    right = right || ((w[end].hasPrefix("و") || w[end].hasPrefix("ف")) && w[end] != "وحده") || Self.starts.contains(w[end])
                }
                return left && right
            }
            if let hit {
                rest(i)
                let arabic = piece(i, hit.end)
                if at == i, case .fixed(let a, let g)? = out.last {
                    out[out.count - 1] = .fixed(arabic: a + " " + arabic, german: g + " " + hit.formula.german)
                } else { out.append(.fixed(arabic: arabic, german: hit.formula.german)) }
                i = hit.end; at = i; before = true
            } else { i += 1 }
        }
        rest(w.count)
        return out
    }
}
