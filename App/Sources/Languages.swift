import Foundation

/// Languages people can read the khutbah in, and languages a khutbah can be
/// given in. The app's own buttons stay in English for now.
struct AppLanguage: Identifiable, Hashable {
    let code: String
    let name: String       // in its own language
    let english: String
    var id: String { code }
    var isRTL: Bool { ["ar", "fa", "ps", "ur"].contains(code) }
    var label: String { name == english ? name : "\(name) – \(english)" }
}

enum Languages {

    /// Translation targets (the server translates once per language in use).
    static let targets: [AppLanguage] = [
        .init(code: "en", name: "English", english: "English"),
        .init(code: "de", name: "Deutsch", english: "German"),
        .init(code: "tr", name: "Türkçe", english: "Turkish"),
        .init(code: "fa", name: "دری / فارسی", english: "Dari / Persian"),
        .init(code: "ps", name: "پښتو", english: "Pashto"),
        .init(code: "ur", name: "اردو", english: "Urdu"),
        .init(code: "ar", name: "العربية", english: "Arabic"),
        .init(code: "bs", name: "Bosanski", english: "Bosnian"),
        .init(code: "sq", name: "Shqip", english: "Albanian"),
        .init(code: "ku", name: "Kurdî", english: "Kurdish"),
        .init(code: "nl", name: "Nederlands", english: "Dutch"),
        .init(code: "fr", name: "Français", english: "French"),
        .init(code: "es", name: "Español", english: "Spanish"),
        .init(code: "it", name: "Italiano", english: "Italian"),
        .init(code: "ru", name: "Русский", english: "Russian"),
        .init(code: "uz", name: "Oʻzbekcha", english: "Uzbek"),
        .init(code: "az", name: "Azərbaycanca", english: "Azerbaijani"),
        .init(code: "id", name: "Bahasa Indonesia", english: "Indonesian"),
        .init(code: "ms", name: "Bahasa Melayu", english: "Malay"),
        .init(code: "bn", name: "বাংলা", english: "Bengali"),
        .init(code: "hi", name: "हिन्दी", english: "Hindi"),
        .init(code: "ta", name: "தமிழ்", english: "Tamil"),
        .init(code: "so", name: "Soomaali", english: "Somali"),
        .init(code: "sw", name: "Kiswahili", english: "Swahili"),
        .init(code: "ha", name: "Hausa", english: "Hausa"),
        .init(code: "zh", name: "中文", english: "Chinese"),
    ]

    /// Languages a khutbah can be given in (set by the phone that records).
    static let sources: [AppLanguage] = [
        .init(code: "auto", name: "Detect automatically", english: "Detect automatically"),
        .init(code: "ar", name: "العربية", english: "Arabic"),
        .init(code: "tr", name: "Türkçe", english: "Turkish"),
        .init(code: "fa", name: "دری / فارسی", english: "Dari / Persian"),
        .init(code: "ps", name: "پښتو", english: "Pashto"),
        .init(code: "ur", name: "اردو", english: "Urdu"),
        .init(code: "bs", name: "Bosanski", english: "Bosnian"),
        .init(code: "sq", name: "Shqip", english: "Albanian"),
        .init(code: "de", name: "Deutsch", english: "German"),
        .init(code: "en", name: "English", english: "English"),
        .init(code: "fr", name: "Français", english: "French"),
        .init(code: "ru", name: "Русский", english: "Russian"),
        .init(code: "id", name: "Bahasa Indonesia", english: "Indonesian"),
        .init(code: "bn", name: "বাংলা", english: "Bengali"),
        .init(code: "so", name: "Soomaali", english: "Somali"),
    ]

    static func target(_ code: String) -> AppLanguage {
        targets.first { $0.code == code } ?? targets[0]
    }

    /// Reading language: chosen in Settings, else the phone's language if
    /// supported, else English.
    static var currentTarget: String {
        if let v = UserDefaults.standard.string(forKey: "targetLang"), !v.isEmpty { return v }
        // Not Locale.current: that only knows the languages of the app's own buttons.
        let phone = Locale.preferredLanguages.compactMap { Locale(identifier: $0).language.languageCode?.identifier }
        return phone.first { code in targets.contains { $0.code == code } } ?? "en"
    }

    static var currentSource: String {
        UserDefaults.standard.string(forKey: "sourceLang") ?? "auto"
    }
}
