import SwiftUI

/// The languages this phone can write itself, each with its own download.
/// Written out for each language: their endings change with it.
extension SpeechPackage {
    private var isTurkish: Bool { self == .turkish }

    var name: LocalizedStringKey { isTurkish ? "Turkish" : "Arabic" }
    var loadTitle: LocalizedStringKey { isTurkish ? "Load Turkish once" : "Load Arabic once" }
    /// With Arabic for the verses of the Quran, unless it is there already.
    @MainActor var megabytesToLoad: Int { SpeechModel.of(language)?.megabytesToLoad ?? megabytes }
    @MainActor var loadButton: LocalizedStringKey { isTurkish ? "Load Turkish (\(megabytesToLoad) MB)" : "Load Arabic (\(megabytes) MB)" }
    @MainActor var loadText: LocalizedStringKey {
        isTurkish ? "You need this to translate Turkish khutbahs. \(megabytesToLoad) MB, once."
            : "You need this to translate Arabic khutbahs. \(megabytes) MB, once."
    }
    var deleteButton: LocalizedStringKey { isTurkish ? "Delete the download for Turkish" : "Delete the download for Arabic" }
    var deleteTitle: LocalizedStringKey { isTurkish ? "Delete the download for Turkish?" : "Delete the download for Arabic?" }
    var deleteText: LocalizedStringKey {
        isTurkish ? "After that this phone cannot translate Turkish khutbahs until you load it again. This frees \(megabytes) MB. Reading along still works."
            : "After that this phone cannot translate Arabic khutbahs until you load it again. This frees \(megabytes) MB. Reading along still works."
    }
}

// MARK: - Settings

/// One row for each language with a download, the others behind the last row.
struct KhutbahLanguageSection: View {
    /// Opens the screen with the download.
    let load: (SpeechPackage) -> Void
    @ObservedObject private var arabic = SpeechModel.of("ar") ?? .arabic
    @AppStorage("sourceLang") private var sourceLang = "ar"

    private static let others = Languages.sources.filter { SpeechPackage.of($0.code) == nil }
    private var chosen: String { Languages.source(sourceLang).code }
    /// Turkish works, but the verses of the Quran are missing.
    private var lacksVerses: Bool { chosen == "tr" && !arabic.wanted && !arabic.tooWeak && SpeechModel.of("tr")?.wanted == true }
    private var isOther: Bool { SpeechPackage.of(chosen) == nil }

    var body: some View {
        Section {
            ForEach(SpeechModel.all, id: \.package.id) { speech in
                let code = speech.package.language
                PhoneLanguageRow(speech: speech, chosen: code == chosen) {
                    sourceLang = code
                    if [.off, .failed, .tooOld].contains(speech.state) || speech.lacksSpace { load(speech.package) }
                } start: {
                    // What is loaded now is meant to be used, unless another one works already.
                    if SpeechModel.of(chosen)?.wanted == false { sourceLang = code }
                    speech.turn(true)
                }
                .listRowBackground(code == chosen ? Theme.chosen : Theme.card)
            }
            LanguageRow(title: String(localized: "Other languages"), languages: Self.others,
                        selection: Binding(get: { chosen }, set: { sourceLang = $0 }), leading: PhoneLanguageRow.indent)
                .overlay(alignment: .leading) { if isOther { Tick().padding(.leading, LanguageRow.margin) } }
                .listRowInsets(EdgeInsets())
                .listRowBackground(isOther ? Theme.chosen : Theme.card)
        } header: {
            Text("Khutbah language")
        } footer: {
            Text(isOther ? "In this language your phone cannot write the text itself. The sound goes through our server to OpenAI in the USA and to Cloudflare."
                 : lacksVerses ? "Load Arabic too, so that verses of the Quran appear in Turkish khutbahs."
                 : "For Arabic and Turkish your phone needs one download each. Then the sound stays on your phone.")
                .foregroundStyle(Theme.secondary)
        }
        .listRowSeparatorTint(Theme.hairline)
    }
}

private struct Tick: View {
    var body: some View {
        Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Theme.accent)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // its column does not grow with the text
            .accessibilityHidden(true)
    }
}

/// A view of its own: every megabyte draws only this row anew.
private struct PhoneLanguageRow: View {
    @ObservedObject var speech: SpeechModel
    let chosen: Bool
    let choose: () -> Void
    let start: () -> Void
    @State private var askToDelete = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Where the names begin; the tick stands before them.
    static let indent = LanguageRow.margin + tick
    private static let tick: CGFloat = 28

    var body: some View {
        // Very large text: the button comes below the words.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button(action: choose) { words }.buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            controls.padding(.leading, typeSize.isAccessibilitySize ? Self.tick : 0)
        }
        .listRowInsets(EdgeInsets(top: 8, leading: LanguageRow.margin, bottom: 8, trailing: 10))
        .alert(speech.package.deleteTitle, isPresented: $askToDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { speech.deleteFiles() }
        } message: {
            Text(speech.package.deleteText)
        }
    }

    private var words: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) { if chosen { Tick() } }.frame(width: Self.tick, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(speech.package.name).foregroundStyle(Theme.text)
                (chosen ? Text("Selected") + Text(verbatim: " · ") + line : line)
                    .font(.footnote).monospacedDigit().foregroundStyle(Theme.secondary)
                if case .loading(let mb) = speech.state {
                    ProgressView(value: Double(min(mb, speech.megabytes)), total: Double(speech.megabytes))
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var line: Text {
        switch speech.state {
        case .ready: return Text("Loaded, \(speech.megabytes) MB")
        case .off: return Text("Not loaded, \(speech.megabytesToLoad) MB")
        case .tooOld: return speech.tooWeak ? Text("Needs an iPhone 13 or later") : Text("Too slow on this iPhone")
        default: return speech.stateLine ?? Text(verbatim: "")
        }
    }

    @ViewBuilder private var controls: some View {
        switch speech.state {
        case .ready: trash
        case .off, .noSpace: small("Load", start)
        case .loading, .waitingForInternet: small("Cancel") { speech.turn(false) }
        case .waitingForWiFi: small("Use mobile data") { speech.useMobileData() }
        case .failed: small("Try again") { speech.tryAgain() }
        case .tooOld:
            if !speech.tooWeak { small("Try again", start) }
            if speech.hasFiles { trash }
        case .checking: EmptyView()
        }
    }

    private func small(_ title: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 15).frame(minHeight: 34)
                .background(Theme.smallButton, in: Capsule())
                .frame(minHeight: 44)   // to touch
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // "Load" alone does not say what.
        .accessibilityLabel(Text(speech.package.name) + Text(verbatim: ", ") + Text(title))
    }

    private var trash: some View {
        Button { askToDelete = true } label: {
            Image(systemName: "trash").foregroundStyle(speech.recording ? Theme.tertiary : Theme.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(speech.recording)   // it is being used
        .accessibilityLabel(Text(speech.package.deleteButton))
    }
}

// MARK: - First start

/// Which language is the khutbah in? With that it is clear what to load.
struct LanguageQuestion: View {
    /// nil: not now.
    let answer: (String?) -> Void
    @State private var chosen: SpeechPackage?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GuideScreen(title: "In which language is your khutbah?", button: chosen?.loadButton ?? "Load",
                        action: { if let chosen { answer(chosen.language) } }, second: "Not now", secondAction: { answer(nil) },
                        enabled: chosen != nil) {
                PrayerRug(fades: true)
            } details: {
                VStack(spacing: 10) {
                    ForEach(SpeechPackage.all) { option($0) }
                    Menu {
                        ForEach(Languages.sources.filter { SpeechPackage.of($0.code) == nil }) { l in
                            Button { answer(l.code) } label: { Text(verbatim: l.name) }
                        }
                    } label: {
                        Text("Another language").font(.body.weight(.medium)).foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .menuOrder(.fixed)
                }
                .padding(.top, 4)
            }
        }
    }

    private func option(_ p: SpeechPackage) -> some View {
        let on = chosen == p
        return Button { chosen = p } label: {
            HStack {
                Text(p.name).fontWeight(.medium).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text("\(p.megabytesToLoad) MB").monospacedDigit().foregroundStyle(Theme.secondary)
            }
            .font(.body)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? Theme.accent : Theme.hairline, lineWidth: on ? 2 : 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
