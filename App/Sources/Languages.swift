import SwiftUI

/// Languages people can read the khutbah in, and the language of
/// the khutbah. The app's own buttons stay in English for now.
struct AppLanguage: Identifiable, Hashable {
    let code: String
    let name: String       // in its own language
    let english: String
    var id: String { code }
    var isRTL: Bool { ["ar", "fa", "ps", "ur"].contains(code) }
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

    /// Languages a khutbah can be given in (set by the phone that records).
    /// The phone writes Arabic itself; the sound of the others goes to OpenAI.
    static let sources: [AppLanguage] = [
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

    static func source(_ code: String) -> AppLanguage { sources.first { $0.code == code } ?? sources[0] }

    /// Arabic unless something else was chosen ("auto" is from old versions).
    static var currentSource: String { source(UserDefaults.standard.string(forKey: "sourceLang") ?? "ar").code }
}

/// The menu with the languages. The screens around it are drawn anew all the
/// time (every megabyte of the download, every sentence); each time the open
/// menu would jump back to its beginning. So it only changes with the choice.
struct LanguagePicker: View, Equatable {
    private let title: LocalizedStringKey
    private let languages: [AppLanguage]
    private let choose: (String) -> Void
    /// The choice when this was made: a binding would already tell the new one.
    private let code: String

    init(_ title: LocalizedStringKey, languages: [AppLanguage], selection: Binding<String>) {
        self.title = title
        self.languages = languages
        code = selection.wrappedValue
        choose = { selection.wrappedValue = $0 }
    }

    nonisolated static func == (a: Self, b: Self) -> Bool { a.code == b.code }

    var body: some View {
        Picker(title, selection: Binding(get: { code }, set: { choose($0) })) {
            ForEach(languages) { Text(verbatim: $0.name).tag($0.code) }
        }
    }
}
