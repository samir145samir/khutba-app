import SwiftUI

/// A row with a language; a tap anywhere on it leads to the page with all of them.
///
/// The page is pushed where a NavigationStack says how (showLanguages), and
/// covers the screen everywhere else. What is drawn anew behind it (every
/// megabyte of the download, every sentence of the khutbah) does not move it.
struct LanguageRow: View {
    let title: String
    let languages: [AppLanguage]
    @Binding var selection: String
    var color = InkColor.ink
    var minHeight: CGFloat = 56
    /// Left and right of the text: none, the page has its own margins.
    static let margin: CGFloat = 0
    var leading: CGFloat = LanguageRow.margin
    /// The thin line below it.
    var line = true
    @State private var open = false
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.showLanguages) private var showLanguages

    private var choice: LanguageChoice { LanguageChoice(title: title, languages: languages, selection: $selection) }
    private var name: String { languages.first { $0.code == selection }?.name ?? "" }

    var body: some View {
        Button {
            if let showLanguages { showLanguages(choice) } else { open = true }
        } label: {
            content
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
                .padding(.leading, leading)
                .overlay(alignment: .bottom) { if line { InkLine() } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: name))
        .fullScreenCover(isPresented: $open) { LanguagePage(choice: choice) }
    }

    @ViewBuilder private var content: some View {
        // Side by side there is no room for both at the largest text.
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) { label; value }
        } else {
            HStack(spacing: 16) { label; Spacer(minLength: 0); value }
        }
    }

    private var label: some View {
        Text(verbatim: title).ink(.body).multilineTextAlignment(.leading).foregroundStyle(InkColor.ink)
    }

    private var value: some View {
        Text(verbatim: name).ink(.strong).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.6)   // no word is split
    }
}

/// What the page with the languages needs.
struct LanguageChoice {
    let title: String
    let languages: [AppLanguage]
    let selection: Binding<String>
}

/// Every language in its own script. A tap chooses it and leads back.
struct LanguagePage: View {
    let choice: LanguageChoice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { page in
            InkSubpage(title: Text(verbatim: choice.title)) {
                InkLine()
                ForEach(choice.languages) { language in
                    InkChoiceRow(language.name, chosen: language.code == choice.selection.wrappedValue) {
                        choice.selection.wrappedValue = language.code
                        dismiss()
                    }
                    .id(language.code)
                }
            }
            .onAppear { page.scrollTo(choice.selection.wrappedValue, anchor: .center) }
        }
    }
}

private struct ShowLanguagesKey: EnvironmentKey {
    static let defaultValue: ((LanguageChoice) -> Void)? = nil
}

extension EnvironmentValues {
    /// How a LanguageRow opens its page inside a NavigationStack.
    var showLanguages: ((LanguageChoice) -> Void)? {
        get { self[ShowLanguagesKey.self] }
        set { self[ShowLanguagesKey.self] = newValue }
    }
}
