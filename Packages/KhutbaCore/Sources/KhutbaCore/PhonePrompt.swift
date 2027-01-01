import Foundation

/// Private test build: the request to Hy-MT3-7B, Arabic to German, exactly as
/// in the measurement of 31 Dec 2026.
public enum PhonePrompt {
    /// Longest first.
    static let terms: [(String, String)] = [
        ("صلى الله عليه وسلم", "Allahs Segen und Frieden auf ihm"),
        ("سيدنا ونبينا محمد", "unser Herr und Prophet Muhammad"),
        ("رضي الله عنهما", "möge Allah mit beiden zufrieden sein"),
        ("عيد الفطر", "Fest des Fastenbrechens"),
        ("عيد الأضحى", "Opferfest"),
        ("مكارم الأخلاق", "edle Charakterzüge"),
        ("رضي الله عنها", "möge Allah mit ihr zufrieden sein"),
        ("رضي الله عنه", "möge Allah mit ihm zufrieden sein"),
        ("عليه السلام", "Friede sei mit ihm"),
        ("لا شريك له", "Er hat keinen Teilhaber"),
        ("رحمكم الله", "möge Allah sich eurer erbarmen"),
        ("تقوى الله", "Gottesfurcht"),
        ("سنة النبي", "Sunna des Propheten"),
        ("حسن الخلق", "guter Charakter"),
        ("عباد الله", "Diener Allahs"),
        ("سنة نبيه", "Sunna Seines Propheten"),
        ("ذكر الله", "Gedenken an Allah"),
        ("أما بعد", "Nun denn"),
        ("تهليل", "Bekenntnis „Es gibt keinen Gott außer Allah“"),
        ("تكبير", "Ausruf „Allahu akbar“"),
        ("سفور", "freizügige Kleidung"),
        ("أخلاق", "Charakter"),
        ("نميمة", "Verleumdung"),
        ("تقوى", "Gottesfurcht"),
        ("دنيا", "Diesseits"),
        ("آخرة", "Jenseits"),
        ("فتنة", "Prüfung"),
        ("خطبة", "Freitagspredigt"),
        ("غيبة", "üble Nachrede"),
        ("توبة", "Reue"),
        ("دعاء", "Bittgebet"),
        ("زكاة", "Zakat"),
        ("صدقة", "Almosen"),
        ("رحمن", "Allerbarmer"),
        ("صبر", "Geduld"),
        ("أمة", "Umma"),
        ("فتن", "Prüfungen"),
        ("شرك", "Beigesellung")
    ]
    // Before a term only "and, so, with, for, like" and the article.
    private static let rules: [(NSRegularExpression, String)] = terms.map {
        (try! NSRegularExpression(pattern: "(?<!\\w)(?:[وف]?(?:[بك]?ال|لل|[بلك])?|[وف])(\($0.0))(?!\\w)"), $0.1)
    }

    /// Terms of the word list that occur in the text, as written there.
    static func words(_ text: String, most: Int = 8) -> [(String, String)] {
        let plain = String(String.UnicodeScalarView(text.unicodeScalars.filter { !(0x064B...0x065F).contains($0.value) && $0.value != 0x0670 && $0.value != 0x0640 }))
        var found: [(String, String)] = [], taken: [NSRange] = []
        for (rule, german) in rules {
            for m in rule.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
                if taken.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) { continue }
                taken.append(m.range)
                guard let r = Range(m.range, in: plain) else { continue }
                let word = String(plain[r])
                if !found.contains(where: { $0.0 == word && $0.1 == german }) { found.append((word, german)) }
            }
        }
        return Array(found.prefix(most))
    }

    /// before: the one or two pieces said just before.
    public static func german(_ text: String, before: [String]) -> String {
        let list = words(text)
        var p = list.isEmpty ? "" : "Reference the following translations:\n" + list.map { "\($0.0) translates to \($0.1)" }.joined(separator: "\n") + "\n\n"
        let past = before.filter { !$0.isEmpty }.suffix(2)
        if past.isEmpty {
            return p + "Translate the following text into German. Note that you must ONLY output the translated result without any additional explanation:\n\n\(text)"
        }
        p = "[Background Information]\n" + past.joined(separator: "\n") + "\n\n" + p
        return p + "Please translate the following text into German, taking the provided background information into consideration.\n\n[Source Text]\n\(text)"
    }

    private static let echo = "Unter Berücksichtigung der bereitgestellten"

    /// The answer while it is still being written. Empty as long as it could
    /// be the repeated request (see `clean`).
    public static func soFar(_ answer: String) -> String {
        let t = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count < echo.count { return echo.hasPrefix(t) ? "" : t }
        return t.hasPrefix(echo) && !t.contains(":\n\n") ? "" : clean(t)
    }

    /// Now and then the model repeats the request before it answers.
    public static func clean(_ answer: String) -> String {
        let t = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix(echo), let cut = t.range(of: ":\n\n") else { return t }
        return String(t[cut.upperBound...])
    }
}
