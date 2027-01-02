import SwiftUI

/// The languages this phone can write itself, with one download for both.
extension SpeechPackage {
    var name: String { self == .turkish ? String(localized: "Turkish") : String(localized: "Arabic") }
}

// MARK: - Settings

/// The language is only a choice. The download stands below it, once for both.
/// Rows for a page with the margins of the app, not for a Form.
struct KhutbahLanguageSection: View {
    /// Opens the screen with the download.
    let load: () -> Void
    @ObservedObject private var speech = SpeechDownload.shared
    @AppStorage("sourceLang") private var sourceLang = "ar"

    private static let others = Languages.sources.filter { SpeechPackage.of($0.code) == nil }
    private var chosen: String { Languages.source(sourceLang).code }
    private var isOther: Bool { SpeechPackage.of(chosen) == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkGroupTitle("Khutbah language")
            ForEach(SpeechPackage.all) { p in
                InkChoiceRow(p.name, chosen: p.language == chosen) {
                    sourceLang = p.language
                    if speech.canLoad, SpeechModel.of(p.language)?.state != .ready { load() }
                }
            }
            LanguageRow(title: String(localized: "Other languages"), languages: Self.others,
                        selection: Binding(get: { chosen }, set: { sourceLang = $0 }))
                .overlay(alignment: .leading) { if isOther { InkShortThread().padding(.leading, -14) } }
            DownloadRow(speech: speech)
            InkHint(isOther ? "In this language your phone cannot write the text itself. The sound goes through our server to OpenAI in the USA and to Cloudflare."
                    : "The sound stays on your phone.")
        }
    }
}

/// How far the download is, with the one button that fits.
private struct DownloadRow: View {
    @ObservedObject var speech: SpeechDownload
    #if !STORE
    @ObservedObject private var local = LocalMode.shared
    #endif
    @State private var askToDelete = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large text: the button comes below the words.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            words
            controls
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
        .overlay(alignment: .bottom) { InkLine() }
        .sheet(isPresented: $askToDelete) {
            InkQuestionSheet {
                InkQuestion(title: "Delete the language models?",
                            text: "After that this phone cannot translate khutbahs until you load them again. This frees \(speech.megabytes) MB. Reading along still works.",
                            yes: "Delete",
                            confirm: { askToDelete = false; speech.deleteFiles() },
                            cancel: { askToDelete = false })
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Language models").ink(.body).foregroundStyle(InkColor.ink)
            line.monospacedDigit().ink(.small).foregroundStyle(InkColor.quiet)
            if case .loading(let mb) = speech.state { bar(Double(mb) / Double(max(1, speech.megabytes))) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// A red thread that gets longer.
    private func bar(_ part: Double) -> some View {
        Rectangle().fill(InkColor.line)
            .overlay(alignment: .leading) {
                GeometryReader { room in
                    Rectangle().fill(InkColor.red)
                        .frame(width: room.size.width * CGFloat(min(1, max(0, part))))
                }
            }
            .frame(height: 3)
            .padding(.top, 5)
            .accessibilityHidden(true)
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
        if speech.hasFiles { delete }
    }

    private func small(_ title: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(title, action: act)
            .buttonStyle(InkWords())
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            // "Load" alone does not say what.
            .accessibilityLabel(Text("Language models") + Text(verbatim: ", ") + Text(title))
    }

    private var usedHere: Bool {
        #if !STORE
        return local.active
        #else
        return false
        #endif
    }

    private var delete: some View {
        Button("Delete") { askToDelete = true }
            .buttonStyle(InkWords())
            .disabled(speech.recording || usedHere)   // it is being used
            .accessibilityLabel("Delete the language models")
    }
}

/// A question from below, as high as its words, for a row inside a page that
/// scrolls (`inkSheet` belongs on the whole page).
struct InkQuestionSheet<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var height: CGFloat = 340

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
                .ink(.body)
                .foregroundStyle(InkColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 30)
                .inkAboveEdge()
                .background {
                    GeometryReader { room in
                        Color.clear.onChange(of: room.size.height, initial: true) { _, new in height = new }
                    }
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationCornerRadius(0)
        .presentationBackground(InkColor.sheet)
    }
}

// MARK: - First start

/// Which language is the khutbah in? The download is the same for both.
struct LanguageQuestion: View {
    /// nil: not now.
    let answer: (String?) -> Void
    @State private var chosen: SpeechPackage?
    @State private var showOthers = false

    private static let others = Languages.sources.filter { SpeechPackage.of($0.code) == nil }

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                title
                Spacer(minLength: 20)
                choices
                Spacer(minLength: 20)
                buttons
            }
            ScrollView {
                VStack(spacing: 0) {
                    title
                    choices.padding(.vertical, 20)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                buttons.padding(.top, 12).background(InkColor.paper.ignoresSafeArea(edges: .bottom))
            }
        }
        .background(InkColor.paper.ignoresSafeArea())
        .geometryGroup()   // words and paper come in together
        .inkSheet(isPresented: $showOthers) { otherLanguages }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var title: some View {
        Text("In which language is your khutbah?")
            .ink(.title)
            .foregroundStyle(InkColor.ink)
            .accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.top, 56)
    }

    /// Nothing is chosen for the person. The red thread runs to what they choose.
    private var choices: some View {
        VStack(spacing: 0) {
            ForEach(SpeechPackage.all) { p in
                InkChoice(title: p.name, chosen: chosen == p) { chosen = p }
            }
            InkChoice(title: String(localized: "Another language"), chosen: false) { showOthers = true }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 30)
    }

    @MainActor private var buttons: some View {
        VStack(spacing: 8) {
            Button { if let chosen { answer(chosen.language) } } label: { Text("Load (\(SpeechDownload.shared.megabytes) MB)") }
                .buttonStyle(InkButton(.main))
                .disabled(chosen == nil)
            Button { answer(nil) } label: { Text("Not now") }
                .buttonStyle(InkButton(.second))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 28)
        .inkAboveEdge()
    }

    /// Every language in its own script; they need no download.
    private var otherLanguages: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Self.others) { l in
                    Button { answer(l.code) } label: {
                        Text(verbatim: l.name)
                            .ink(InkRole(size: 19, weight: 400, line: 1.3))
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .overlay(alignment: .bottom) { InkLine() }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 430)
        .scrollIndicatorsFlash(onAppear: true)   // there is more below
    }
}
