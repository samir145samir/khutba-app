import SwiftUI

/// The languages this phone can write itself, with one download for both.
extension SpeechPackage {
    var name: LocalizedStringKey { self == .turkish ? "Turkish" : "Arabic" }
}

// MARK: - Settings

/// The language is only a choice. The download stands below it, once for both.
struct KhutbahLanguageSection: View {
    /// Opens the screen with the download.
    let load: () -> Void
    @ObservedObject private var speech = SpeechDownload.shared
    @AppStorage("sourceLang") private var sourceLang = "ar"

    private static let others = Languages.sources.filter { SpeechPackage.of($0.code) == nil }
    private var chosen: String { Languages.source(sourceLang).code }
    private var isOther: Bool { SpeechPackage.of(chosen) == nil }

    var body: some View {
        Section {
            ForEach(SpeechPackage.all) { p in
                let on = p.language == chosen
                Button {
                    sourceLang = p.language
                    if speech.canLoad, SpeechModel.of(p.language)?.state != .ready { load() }
                } label: {
                    HStack(spacing: 0) {
                        ZStack(alignment: .leading) { if on { Tick() } }.frame(width: Tick.width, alignment: .leading)
                        Text(p.name).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .listRowInsets(EdgeInsets(top: 4, leading: LanguageRow.margin, bottom: 4, trailing: 10))
                .listRowBackground(on ? Theme.chosen : Theme.card)
            }
            LanguageRow(title: String(localized: "Other languages"), languages: Self.others,
                        selection: Binding(get: { chosen }, set: { sourceLang = $0 }), leading: LanguageRow.margin + Tick.width)
                .overlay(alignment: .leading) { if isOther { Tick().padding(.leading, LanguageRow.margin) } }
                .listRowInsets(EdgeInsets())
                .listRowBackground(isOther ? Theme.chosen : Theme.card)
        } header: {
            Text("Khutbah language")
        } footer: {
            if isOther {
                Text("In this language your phone cannot write the text itself. The sound goes through our server to OpenAI in the USA and to Cloudflare.")
                    .foregroundStyle(Theme.secondary)
            }
        }
        .listRowSeparatorTint(Theme.hairline)

        Section { DownloadRow(speech: speech).listRowBackground(Theme.card) } footer: {
            if !isOther { Text("The sound stays on your phone.").foregroundStyle(Theme.secondary) }
        }
    }
}

private struct Tick: View {
    static let width: CGFloat = 28
    var body: some View {
        Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Theme.accent)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)   // its column does not grow with the text
            .accessibilityHidden(true)
    }
}

/// How far the download is, with the one button that fits.
private struct DownloadRow: View {
    @ObservedObject var speech: SpeechDownload
    @State private var askToDelete = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large text: the button comes below the words.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            words
            controls
        }
        .listRowInsets(EdgeInsets(top: 8, leading: LanguageRow.margin, bottom: 8, trailing: 10))
        .alert("Delete the download?", isPresented: $askToDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { speech.deleteFiles() }
        } message: {
            Text("After that this phone cannot translate Arabic and Turkish khutbahs until you load it again. This frees \(speech.megabytes) MB. Reading along still works.")
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Arabic and Turkish").foregroundStyle(Theme.text)
            line.font(.footnote).monospacedDigit().foregroundStyle(Theme.secondary)
            if case .loading(let mb) = speech.state {
                ProgressView(value: Double(min(mb, speech.megabytes)), total: Double(speech.megabytes))
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var line: Text {
        switch speech.state {
        case .ready: return Text("Loaded, \(speech.megabytes) MB")
        case .off: return Text("Not loaded, \(speech.megabytes) MB")
        case .tooOld: return speech.tooWeak ? Text("Needs an iPhone 13 or later") : Text("Too slow on this iPhone")
        default: return speech.stateLine ?? Text(verbatim: "")
        }
    }

    @ViewBuilder private var controls: some View {
        switch speech.state {
        case .off, .noSpace: small("Load") { speech.turn(true) }
        case .loading, .waitingForInternet: if !speech.hasFiles { small("Cancel") { speech.turn(false) } }
        case .waitingForWiFi: small("Use mobile data") { speech.useMobileData() }
        case .failed: small("Try again") { speech.tryAgain() }
        case .tooOld: if !speech.tooWeak { small("Try again") { speech.turn(true) } }
        case .checking, .ready: EmptyView()
        }
        // One language can be there already while the other one loads.
        if speech.hasFiles { trash }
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
        .accessibilityLabel(Text("Arabic and Turkish") + Text(verbatim: ", ") + Text(title))
    }

    private var trash: some View {
        Button { askToDelete = true } label: {
            Image(systemName: "trash").foregroundStyle(speech.recording ? Theme.tertiary : Theme.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(speech.recording)   // it is being used
        .accessibilityLabel("Delete the download")
    }
}

// MARK: - First start

/// Which language is the khutbah in? The download is the same for both.
struct LanguageQuestion: View {
    /// nil: not now.
    let answer: (String?) -> Void
    @State private var chosen: SpeechPackage?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GuideScreen(title: "In which language is your khutbah?", button: "Load (\(SpeechDownload.shared.megabytes) MB)",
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
