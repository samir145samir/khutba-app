import Foundation

public struct QuranVerse: Identifiable, Hashable, Sendable {
    public let surah: Int
    public let ayah: Int
    public let surahName: String
    public let arabic: String
    public let english: String
    public var id: String { "\(surah):\(ayah)" }
    public var reference: String { "\(surahName) \(surah):\(ayah)" }
}

/// Local Quran database plus a fuzzy matcher that finds which verses a piece of
/// transcribed Arabic contains. Works fully offline.
public final class QuranIndex: @unchecked Sendable {

    public let verses: [QuranVerse]
    public let sourceNote: String
    private let skeletons: [[String]]
    private let bigramSets: [Set<Bigram>]
    private var index: [Bigram: [Int]] = [:]

    struct Bigram: Hashable { let a: String; let b: String }

    private struct File: Decodable {
        let source: String
        let surahs: [Surah]
        struct Surah: Decodable { let n: Int; let name: String; let en: String; let v: [[String]] }
    }

    public static let shared: QuranIndex = {
        guard let url = Bundle.module.url(forResource: "quran", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let index = try? QuranIndex(jsonData: data) else {
            fatalError("quran.json missing from KhutbaCore bundle")
        }
        return index
    }()

    public init(jsonData: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: jsonData)
        var vs: [QuranVerse] = []
        for s in file.surahs {
            for (i, pair) in s.v.enumerated() where pair.count == 2 {
                vs.append(QuranVerse(surah: s.n, ayah: i + 1, surahName: s.name,
                                     arabic: pair[0], english: pair[1]))
            }
        }
        verses = vs
        sourceNote = file.source
        skeletons = vs.map { ArabicNormalizer.skeletonWords($0.arabic) }
        bigramSets = skeletons.map { Self.bigrams($0) }
        for (k, set) in bigramSets.enumerated() {
            for b in set { index[b, default: []].append(k) }
        }
    }

    static func bigrams(_ w: [String]) -> Set<Bigram> {
        guard w.count >= 2 else { return [] }
        var s = Set<Bigram>()
        for i in 0..<(w.count - 1) { s.insert(Bigram(a: w[i], b: w[i + 1])) }
        return s
    }

    public func verse(surah: Int, ayah: Int) -> QuranVerse? {
        verses.first { $0.surah == surah && $0.ayah == ayah }
    }

    /// Returns the verses recited in `text`, in Quran order. Empty when the
    /// text is ordinary speech.
    public func match(_ text: String) -> [QuranVerse] {
        var remaining = Self.bigrams(ArabicNormalizer.skeletonWords(text))
        var accepted: [Int] = []

        while !remaining.isEmpty {
            var votes: [Int: Int] = [:]
            for b in remaining {
                for k in index[b] ?? [] { votes[k, default: 0] += 1 }
            }
            var best: (k: Int, adjFull: Bool, count: Int, cov: Double)?
            for (k, c) in votes {
                let total = bigramSets[k].count
                guard total > 0 else { continue }
                let cov = Double(c) / Double(total)
                let adjacent = accepted.contains { abs($0 - k) == 1 }
                let adjFull = adjacent && cov >= 0.99
                let strong = c >= 3 && (c >= 5 || cov >= 0.6)
                guard strong || adjFull else { continue }
                let cand = (k: k, adjFull: adjFull, count: c, cov: cov)
                if let b = best {
                    if (cand.adjFull ? 1 : 0, cand.count, cand.cov, -cand.k)
                        > (b.adjFull ? 1 : 0, b.count, b.cov, -b.k) {
                        best = cand
                    }
                } else {
                    best = cand
                }
            }
            guard let chosen = best else { break }
            accepted.append(chosen.k)
            remaining.subtract(bigramSets[chosen.k])
        }
        return accepted.sorted().map { verses[$0] }
    }
}
