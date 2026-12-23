import Foundation

public struct QuranVerse: Identifiable, Hashable, Sendable {
    public let surah: Int
    public let ayah: Int
    public let surahName: String
    public let arabic: String
    public let english: String
    /// Position in the whole Quran (0...6235); neighbours differ by 1.
    public let number: Int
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
                                     arabic: Self.readable(pair[0]), english: pair[1], number: vs.count))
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

    /// The source writes the open tanween with signs that only its own font
    /// draws as tanween; the iPhone would show another vowel. Same reading,
    /// with the ordinary signs.
    static func readable(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            switch s.value {
            case 0x0657: out.append("\u{064B}")
            case 0x065E: out.append("\u{064C}")
            case 0x0656: out.append("\u{064D}")
            default: out.append(s)
            }
        }
        return String(out)
    }

    static func bigrams(_ w: [String]) -> Set<Bigram> {
        guard w.count >= 2 else { return [] }
        var s = Set<Bigram>()
        for i in 0..<(w.count - 1) { s.insert(Bigram(a: w[i], b: w[i + 1])) }
        return s
    }

    // MARK: Verified translations in other languages (bundled, compressed)

    public struct VerseTranslation: Hashable, Sendable {
        public let text: String
        public let translator: String
        /// False when no verified translation exists for the language and
        /// the English one is shown instead.
        public let isRequestedLanguage: Bool
    }

    /// Who translated each bundled language (QuranEnc unless noted).
    public static let translators: [String: String] = [
        "en": "Saheeh International", "de": "Frank Bubenheim", "tr": "Rowwad Translation Center",
        "fa": "Rowwad Translation Center", "ps": "Rowwad Translation Center", "ur": "Muhammad Junagarhi",
        "bs": "Muhammad Mahanovic", "sq": "Hassan Nahi", "nl": "Rowwad Translation Center", "so": "Abdullah Hasan Yaqoub",
        "id": "Ministry of Religious Affairs", "bn": "Rowwad Translation Center", "fr": "Noor International Center",
        "es": "Noor International Center", "sw": "Ali Mohsin Al-Barwani", "ha": "Abu Bakr Jumi", "ku": "Muhammad Salih Bamoki",
        "zh": "Muhammad Makeen", "ru": "Elmir Kuliev",
    ]

    private var translationCache: [String: [String]] = [:]
    private let cacheLock = NSLock()

    private func load(_ lang: String) -> [String]? {
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let c = translationCache[lang] { return c }
        guard let url = Bundle.module.url(forResource: lang, withExtension: "json.z", subdirectory: "translations"),
              let packed = try? Data(contentsOf: url),
              let data = try? (packed as NSData).decompressed(using: .zlib) as Data,
              let obj = try? JSONDecoder().decode([String: [String]].self, from: data),
              let verses = obj["verses"], verses.count == self.verses.count else { return nil }
        translationCache[lang] = verses
        return verses
    }

    public func translation(of verse: QuranVerse, in lang: String) -> VerseTranslation {
        if lang != "en", let arr = load(lang) {
            return VerseTranslation(text: arr[verse.number], translator: Self.translators[lang] ?? "", isRequestedLanguage: true)
        }
        return VerseTranslation(text: verse.english, translator: "Saheeh International", isRequestedLanguage: lang == "en")
    }

    public func verse(surah: Int, ayah: Int) -> QuranVerse? {
        verses.first { $0.surah == surah && $0.ayah == ayah }
    }

    /// Returns the verses recited in `text`, in Quran order. Empty when the
    /// text is ordinary speech.
    /// - Parameters:
    ///   - after: number of the last verse shown; the next few verses are
    ///     accepted on weaker evidence (recitation continues in order).
    ///   - lenient: the text is known to be recitation (flagged by the
    ///     translator), so short verses may be accepted on full coverage.
    public func match(_ text: String, after hint: Int? = nil, lenient: Bool = false) -> [QuranVerse] {
        find(text, after: hint, lenient: lenient).verses
    }

    /// Part of a verse is only a quote when the verses found make up this much
    /// of what was said. Many hadiths share half a dozen words with a verse.
    static let mostly = 0.8
    static let whole = 0.6

    /// The verses and how much of the text they explain (0...1).
    /// Same rules in backend/public/assets/quran.js.
    func find(_ text: String, after hint: Int? = nil, lenient: Bool = false) -> (verses: [QuranVerse], share: Double) {
        var remaining = Self.bigrams(ArabicNormalizer.skeletonWords(text))
        let all = Double(remaining.count)
        guard !remaining.isEmpty else { return ([], 0) }

        // A fragment of the verse being recited (or the next ones).
        if lenient, let hint {
            for k in hint...min(hint + 3, verses.count - 1) where remaining.isSubset(of: bigramSets[k]) {
                return ([verses[k]], 1)
            }
        }

        var accepted: [Int] = []
        var found: [(k: Int, count: Int, whole: Bool)] = []
        while !remaining.isEmpty {
            var votes: [Int: Int] = [:]
            for b in remaining {
                for k in index[b] ?? [] { votes[k, default: 0] += 1 }
            }
            var best: (key: (Int, Int, Double, Int), k: Int, whole: Bool)?
            for (k, c) in votes {
                let total = bigramSets[k].count
                guard total > 0 else { continue }
                let cov = Double(c) / Double(total)
                let adjacent = accepted.contains { abs($0 - k) == 1 }
                    || (hint.map { (0...3).contains(k - $0) } ?? false)
                let strong = c >= 3 && (c >= 5 || cov >= 0.6)
                let ok = strong || (adjacent && cov >= 0.99)
                    || (lenient && cov >= 0.99) || (lenient && adjacent && cov >= 0.5)
                guard ok else { continue }
                let key = ((adjacent && cov >= 0.5) ? 1 : 0, c, cov, -k)
                if best == nil || key > best!.key { best = (key, k, cov >= Self.whole || (lenient && adjacent && cov >= 0.5)) }
            }
            guard let chosen = best else { break }
            accepted.append(chosen.k)
            found.append((chosen.k, chosen.key.1, chosen.whole))
            remaining.subtract(bigramSets[chosen.k])
        }
        func share() -> Double { Double(found.reduce(0) { $0 + $1.count }) / all }
        if share() < Self.mostly { found.removeAll { !$0.whole } }
        return (found.map(\.k).sorted().map { verses[$0] }, share())
    }
}
