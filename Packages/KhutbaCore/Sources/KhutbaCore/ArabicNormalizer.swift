import Foundation

/// Normalizes Arabic text so that Uthmani Quran script and the plain spelling
/// produced by speech recognition can be compared.
public enum ArabicNormalizer {

    /// Splits text into normalized words: no diacritics, unified letter forms.
    public static func words(_ text: String) -> [String] {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let v = scalar.value
            // Diacritics, Quranic annotation marks, dagger alef, tatweel.
            if (0x0610...0x061A).contains(v) || (0x064B...0x065F).contains(v)
                || v == 0x0670 || (0x06D6...0x06ED).contains(v) || v == 0x0640 {
                continue
            }
            switch v {
            case 0x0623, 0x0625, 0x0622, 0x0671, 0x0672, 0x0673: // أ إ آ ٱ ٲ ٳ
                out.append(Unicode.Scalar(0x0627)!)              // ا
            case 0x0649: out.append(Unicode.Scalar(0x064A)!)      // ى -> ي
            case 0x0629: out.append(Unicode.Scalar(0x0647)!)      // ة -> ه
            case 0x0624: out.append(Unicode.Scalar(0x0648)!)      // ؤ -> و
            case 0x0626: out.append(Unicode.Scalar(0x064A)!)      // ئ -> ي
            case 0x0621: continue                                 // ء
            case 0x0621...0x064A:
                out.append(scalar)
            default:
                out.append(" ")
            }
        }
        return String(out).split(separator: " ").map(String.init)
    }

    /// Like `words`, with what the Quran writes as one word or as two always
    /// written as two.
    public static func split(_ text: String) -> [String] {
        words(text).flatMap { $0 == "مما" ? ["من", "ما"] : $0 == "ومما" ? ["ومن", "ما"] : [$0] }
    }

    /// Consonant skeleton of a normalized word: long vowels removed, because
    /// Uthmani and plain spelling differ mostly in where they write them, and
    /// one way to write the last letter of نعمة.
    public static func skeleton(_ word: String) -> String {
        var s = word.filter { $0 != "ا" && $0 != "و" && $0 != "ي" }
        if s.isEmpty { return word }
        if s.count > 2, s.last == "ت" { s.removeLast(); s.append("ه") }
        return s
    }
}
