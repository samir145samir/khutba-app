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
/// transcribed Arabic contains. Works fully offline. Same rules in
/// backend/public/assets/quran.js; both are tested with search-cases.json.
public final class QuranIndex: @unchecked Sendable {

    public let verses: [QuranVerse]
    public let sourceNote: String
    /// Every word of the Quran in order, its skeleton, and the number of its verse.
    let raw: [String]
    private let bare: [String]
    let verseOf: [Int]
    /// First word of each verse, and one after the last.
    let begins: [Int]
    private let pairs: [Pair: [Int]]
    private let often: [String: Int]
    /// "In the name of Allah": 1:1, and in the middle of 27:30.
    private let basmala: [Int]

    private struct Pair: Hashable { let a: String; let b: String }

    /// Where in the Quran the last verse shown ended (word), and how many
    /// words ago that was said.
    struct End { let q: Int; let ago: Int }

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
        var raw: [String] = [], bare: [String] = [], of: [Int] = [], begins: [Int] = []
        var pairs: [Pair: [Int]] = [:], often: [String: Int] = [:]
        for v in vs {
            begins.append(raw.count)
            for w in ArabicNormalizer.split(v.arabic) {
                let b = ArabicNormalizer.skeleton(w)
                raw.append(w); bare.append(b); of.append(v.number); often[b, default: 0] += 1
            }
        }
        begins.append(raw.count)
        for i in 0..<max(bare.count - 1, 0) where vs[of[i]].surah == vs[of[i + 1]].surah {
            pairs[Pair(a: bare[i], b: bare[i + 1]), default: []].append(i)
        }
        self.raw = raw; self.bare = bare; verseOf = of; self.begins = begins
        self.pairs = pairs; self.often = often
        basmala = bare.count < 4 ? [] : (pairs[Pair(a: bare[0], b: bare[1])] ?? []).filter { $0 + 4 <= bare.count && bare[$0..<$0 + 4] == bare[0..<4] }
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

    // MARK: Verified translations in other languages (bundled, compressed)

    public struct VerseTranslation: Hashable, Sendable {
        public let text: String
        public let translator: String
        /// False when no verified translation exists for the language and
        /// the English one is shown instead.
        public let isRequestedLanguage: Bool
    }

    /// Where a bundled translation comes from. QuranEnc.com asks for the
    /// translator, the source and the version (scripts/quran_data.py).
    public struct Source: Hashable, Sendable {
        public let translator: String
        public let version: String
        let key: String
        public var page: URL { URL(string: "https://quranenc.com/en/browse/\(key)")! }
    }

    /// The same list as in backend/src/web.ts (tested there).
    public static let sources: [String: Source] = [
        "en": Source(translator: "Noor International Center (Saheeh International)", version: "1.1.2", key: "english_saheeh"),
        "de": Source(translator: "Frank Bubenheim, Nadeem Elyas", version: "1.1.6", key: "german_bubenheim"),
        "tr": Source(translator: "Rowwad Translation Center", version: "1.0.4", key: "turkish_rwwad"),
        "fa": Source(translator: "Rowwad Translation Center", version: "1.1.3", key: "persian_ih"),
        "ps": Source(translator: "Rowwad Translation Center", version: "1.0.1", key: "pashto_rwwad"),
        "ur": Source(translator: "Muhammad Junagarhi", version: "1.1.3", key: "urdu_junagarhi"),
        "bs": Source(translator: "Muhammad Mahanovic", version: "1.1.1", key: "bosnian_mihanovich"),
        "sq": Source(translator: "Hassan Nahi", version: "1.1.0", key: "albanian_nahi"),
        "ku": Source(translator: "Muhammad Salih Bamoki", version: "1.1.1", key: "kurdish_bamoki"),
        "nl": Source(translator: "Rowwad Translation Center", version: "2.0.10", key: "dutch_center"),
        "fr": Source(translator: "Noor International Center", version: "1.0.0", key: "french_montada"),
        "es": Source(translator: "Noor International Center", version: "1.0.1", key: "spanish_montada_eu"),
        "it": Source(translator: "Rowwad Translation Center", version: "1.0.2", key: "italian_rwwad"),
        "ru": Source(translator: "Rowwad Translation Center", version: "1.0.1", key: "russian_rwwad"),
        "uz": Source(translator: "Rowwad Translation Center", version: "1.0.4", key: "uzbek_rwwad"),
        "az": Source(translator: "Ali Khan Musayev", version: "1.0.4", key: "azeri_musayev"),
        "id": Source(translator: "Ministry of Religious Affairs", version: "1.0.1", key: "indonesian_affairs"),
        "ms": Source(translator: "Abdullah Basumayyah", version: "1.0.0", key: "malay_basumayyah"),
        "bn": Source(translator: "Rowwad Translation Center", version: "1.1.4", key: "bengali_rwwad"),
        "hi": Source(translator: "Azizul Haq Al-Omari", version: "1.1.5", key: "hindi_omari"),
        "ta": Source(translator: "Omar Sharif", version: "1.0.3", key: "tamil_omar"),
        "so": Source(translator: "Abdullah Hasan Yaqoub", version: "1.0.28", key: "somali_yacob"),
        "sw": Source(translator: "Ali Mohsin Al-Barwani", version: "1.0.1", key: "swahili_barawani"),
        "ha": Source(translator: "Abu Bakr Jumi", version: "1.2.3", key: "hausa_gummi"),
        "zh": Source(translator: "Muhammad Makeen", version: "1.0.2", key: "chinese_makin"),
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
            return VerseTranslation(text: arr[verse.number], translator: Self.sources[lang]?.translator ?? "", isRequestedLanguage: true)
        }
        return VerseTranslation(text: verse.english, translator: "Saheeh International", isRequestedLanguage: lang == "en")
    }

    public func verse(surah: Int, ayah: Int) -> QuranVerse? {
        verses.first { $0.surah == surah && $0.ayah == ayah }
    }

    /// "94:1-8" or "16:90". Empty: there are no such verses.
    func verses(in range: String) -> [QuranVerse] {
        let n = range.split(whereSeparator: { $0 == ":" || $0 == "-" }).compactMap { Int($0) }
        guard n.count == 2 || n.count == 3 else { return [] }
        return verses.filter { $0.surah == n[0] && $0.ayah >= n[1] && $0.ayah <= (n.count == 3 ? n[2] : n[1]) }
    }

    func end(of verse: QuranVerse) -> End { End(q: begins[verse.number + 1], ago: 0) }

    /// Returns the verses recited in `text`, in Quran order. Empty when the
    /// text is ordinary speech.
    public func match(_ text: String) -> [QuranVerse] { find(text).verses }

    // MARK: The rules

    /// The verses replace a sentence that is (nearly) nothing else.
    static let mostly = 0.8

    // Limits, in bits: how rare the words are together. Set on 27 khutbahs and
    // 82 written ones, checked on 20 others. Rather no verse than a wrong one.
    private static let strong = 42.0, cued = 22.0, hadith = 70.0, whole = 30.0, same = 3.0, slip = 4.0, twin = 0.85

    private static let titles = "تعالي|سبحانه|علاه|شانه|جلاله|تنزيله|كتابه"
    private static let said = "قال|يقول|قوله|بقوله|لقوله"
    /// "Allah says", at the end of what was said just before.
    private static let cue = regex("(?:\(said)|القايل|القائل|قائلا|قول)(?: (?:الله|ربنا|ربكم|خالقنا|عز|وجل|سبحانه|وتعالي|تعالي|جل|وعلا|في|علاه|شانه|جلاله|من|القائل|قائل|اسمه|ذكره|ثناوه|الحق|المولي|تبارك|لنا|وهو|اصدق|القائلين|العزيز|كتابه|محكم|تنزيله|المبين|الكريم))+$")
    private static let title = regex("(?:\(titles))$")
    private static let say = regex("(?:^| )[وف]?(?:\(said)|القايل|القائل|قايل|قائل|قول|كتابه|تنزيله)(?: |$)")
    private static let prophet = regex("(?:رسول الله|النبي|نبينا|نبيكم|نبيه|عليه وسلم|والسلام)(?: \\S+){0,3}$")
    /// Words of the preacher that can also open a run.
    private static let intro = regex("^(?:\(titles)|وجل|وعلا|قايل|القايل|\(said))$")
    /// Prayers and hadiths that share words with a verse.
    private static let sayings = regex("يضر مع اسمه|بكلمات الله التامات|ترضون دينه|وحده لا شريك له له الملك|ما تقدم من ذنبه?ا?|لا حول ولا|من بالله وملايكته وكتبه ورسله واليوم الاخر وت")
    /// Said in every khutbah without quoting a verse.
    private static let formulas: Set<String> = Set([
        "الحمد لله رب العالمين", "بسم الله الرحمن الرحيم", "بالله من الشيطان الرجيم", "فاستعذ بالله من الشيطان الرجيم",
        "لا قوه الا بالله", "له الملك وله الحمد", "له الملك وله الحمد وهو علي كل شي قدير", "وهو علي كل شي قدير", "هو علي كل شي قدير",
        "يومن بالله واليوم الاخر", "من كان يومن بالله واليوم الاخر", "صلوا عليه وسلموا تسليما", "اياك نعبد واياك نستعين",
    ].map { ArabicNormalizer.split($0).map(ArabicNormalizer.skeleton).joined(separator: " ") })

    private static func regex(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static func has(_ r: NSRegularExpression, _ t: String) -> Bool {
        r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }

    /// One letter wrong, missing or too many, in words of four letters or more.
    private static func near(_ x: String, _ y: String) -> Bool {
        if x == y { return true }
        let a = Array(x.utf16), b = Array(y.utf16), s = min(a.count, b.count), l = max(a.count, b.count)
        if s < 4 || l - s > 1 { return false }
        var i = 0, j = 0
        while i < s && a[i] == b[i] { i += 1 }
        while j < s - i && a[a.count - 1 - j] == b[b.count - 1 - j] { j += 1 }
        return l - i - j <= 1
    }

    /// Words a..<b of the text are words p..<q of the Quran.
    private struct Run {
        let a, b, p, q: Int
        let score: Double
        /// How many of them also agree with their long vowels.
        let exactly: Int
    }

    /// The longest run of Quran words from word i of the text on, for every
    /// place it could be from; best first. A slip is one word misheard, left
    /// out or put in; two right ones must follow.
    private func runs(_ said: [String], _ w: [String], _ i: Int) -> [Run] {
        let n = w.count, all = bare.count
        var got: [Run] = []
        for s in pairs[Pair(a: w[i], b: w[i + 1])] ?? [] {
            var a = i, p = s, hits = 0.0, slips = 0, score = 0.0, ea = i, ep = s, exactly = 0, slipped = false
            let surah = verses[verseOf[s]].surah
            func ok(_ x: Int, _ y: Int) -> Bool {
                x < n && y < all && w[x] == bare[y] && (x + 1 >= n || (y + 1 < all && w[x + 1] == bare[y + 1]))
            }
            while a < n && p < all && verses[verseOf[p]].surah == surah {
                let same = w[a] == bare[p], close = Self.near(said[a], raw[p])
                if same || close {
                    if close { exactly += 1 }
                    let part = same ? 1 : 0.5
                    hits += part; score += part * log2(Double(all) / Double(often[bare[p]] ?? 1))
                    a += 1; p += 1; ea = a; ep = p; slipped = false
                    continue
                }
                if slipped || slips >= max(1, Int(hits / 5)) { break }
                if ok(a + 1, p + 1) { a += 1; p += 1 } else if ok(a, p + 1) { p += 1 } else if ok(a + 1, p) { a += 1 } else { break }
                slips += 1; slipped = true
            }
            got.append(Run(a: i, b: ea, p: s, q: ep, score: score - Double(slips) * Self.slip, exactly: exactly))
        }
        return got.sorted { $0.score != $1.score ? $0.score > $1.score : $0.exactly != $1.exactly ? $0.exactly > $1.exactly : $0.p < $1.p }
    }

    /// The verses and how much of the text they explain (0...1).
    /// - Parameters:
    ///   - before: what was said just before.
    ///   - last: where the last verse shown ended (`end` of the call before);
    ///     a recitation that goes on there needs less evidence.
    ///   - flagged: the translator says the text is recitation.
    func find(_ text: String, before: String = "", last: End? = nil, flagged: Bool = false)
        -> (verses: [QuranVerse], share: Double, end: End?) {
        let r = search(text, before: before, last: last, flagged: flagged)
        return (r.verses, r.share, r.end)
    }

    /// Words a..<b of the text are words p..<q of the Quran.
    struct Span { let a, b, p, q: Int }

    /// Like `find`, and where in the text the verses are.
    func search(_ text: String, before: String = "", last: End? = nil, flagged: Bool = false)
        -> (verses: [QuranVerse], share: Double, end: End?, spans: [Span]) {
        let said = ArabicNormalizer.split(text), w = said.map(ArabicNormalizer.skeleton), n = w.count
        let pre = ArabicNormalizer.split(before)
        var found = Set<Int>(), covered = 0, i = 0, spans: [Span] = []
        var lastQ = last?.q ?? -99, lastEnd = last.map { -$0.ago } ?? -99
        func bare(_ x: String) -> Substring { x.first == "و" || x.first == "ف" ? x.dropFirst() : x[...] }
        while i + 1 < n {
            var got = runs(said, w, i)
            if !got.isEmpty, Self.has(Self.intro, said[i]), !got.contains(where: { g in
                i + 5 <= n && g.p + 5 <= self.bare.count && (0..<5).allSatisfy { w[i + $0] == self.bare[g.p + $0] }
            }) { got = [] }
            guard let best = got.first else { i += 1; continue }
            let from = i, like = got.filter { $0.p == best.p || ($0.score >= best.score - Self.same && $0.b >= best.b - 1) }
            i = max(i + 1, best.b - (best.b - best.a > 2 ? 0 : 1))
            // Said before every recitation: what follows is searched on its own, or
            // its first words would count as 1:2 or 27:31.
            if let name = basmala.first(where: { best.p >= $0 && best.p < $0 + 4 && best.q > $0 + 4 }),
               !(best.p - lastQ >= -1 && best.p - lastQ <= 4 && from - lastEnd <= 4) {
                i = max(from + 1, best.b - (best.q - name - 4))
                continue
            }
            let lead = (pre.suffix(12) + said[..<from]).suffix(12).joined(separator: " ")
            let cue = Self.has(Self.cue, lead) || (Self.has(Self.title, lead) && Self.has(Self.say, lead))
            let hadith = !cue && Self.has(Self.prophet, lead)
            var c = like.first { $0.p - lastQ >= -1 && $0.p - lastQ <= 4 && from - lastEnd <= 4 }
            let follows = c != nil
            if c == nil && like.count > 1 {
                // The same words in several verses: only if one of them is complete.
                c = like.first { $0.p <= begins[verseOf[$0.p]] + 1 && $0.q >= begins[verseOf[$0.p] + 1] - 1 }
                if c == nil && like.contains(where: { verseOf[$0.p] != verseOf[best.p] }) { continue }
            }
            let r = c ?? best, size = r.b - r.a
            let full = r.p <= begins[verseOf[r.p]] && r.q >= begins[verseOf[r.p] + 1]
            // Nearly the same words in another verse: only what was heard as it is written.
            if !follows, !(full && r.exactly == r.q - r.p) {
                let here = begins[verseOf[r.p]]..<begins[verseOf[r.p] + 1]
                if got.contains(where: { verseOf[$0.p] != verseOf[r.p] && $0.score >= r.score * Self.twin && $0.b - $0.a >= 4 && !here.contains($0.p) }) { continue }
            }
            let trusted = flagged && 2 * size >= n, sure = trusted || cue || follows
            var known = Self.formulas.contains(self.bare[r.p..<r.q].joined(separator: " "))
            if !known {
                let around = (pre.suffix(6) + said[..<min(n, r.b + 3)]).suffix(size + 12).joined(separator: " ")
                known = Self.has(Self.sayings, around)
            }
            if known && !cue && !follows && !(flagged && Double(size) >= Double(n) * Self.mostly) { continue }
            let exact = size == 4 && r.q - r.p == 4 && (0..<4).allSatisfy { bare(said[r.a + $0]) == bare(raw[r.p + $0]) }
            let least = sure ? Self.cued : hadith ? Self.hadith : full ? Self.whole : Self.strong
            let enough = size >= (sure ? 3 : 5) && r.score >= least
            guard enough || (exact && full && !hadith && r.score >= Self.whole) || (full && (trusted || follows)) else { continue }
            var any = false
            for k in verseOf[r.p]...verseOf[r.q - 1] {
                let x = begins[k], y = begins[k + 1]
                if min(r.q, y) - max(r.p, x) >= min(3, y - x) { found.insert(k); any = true }
            }
            if !any { found.insert(verseOf[r.p]) }
            spans.append(Span(a: r.a, b: r.b, p: r.p, q: r.q))
            covered += r.b - max(r.a, lastEnd); lastQ = r.q; lastEnd = r.b
        }
        return (found.sorted().map { verses[$0] }, n > 0 ? Double(covered) / Double(n) : 0,
                lastQ < 0 ? nil : End(q: lastQ, ago: n - lastEnd), spans)
    }
}
