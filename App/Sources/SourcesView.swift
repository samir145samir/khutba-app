import KhutbaCore
import SwiftUI

/// Where the verses, the speech recognition and the fonts come from. The same
/// list as on openkhutbah.com/sources (backend/src/legal.ts).
struct SourcesView: View {
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @State private var showAll = false
    @State private var licence: Licence?

    /// The language the verses are shown in: English where there is no verified translation.
    private var verseLang: String { targetLang == "ar" || QuranIndex.sources[targetLang] != nil ? targetLang : "en" }
    private var others: [AppLanguage] { Languages.targets.filter { $0.code != verseLang && QuranIndex.sources[$0.code] != nil } }

    var body: some View {
        InkSubpage(title: Text("Sources and licences")) {
            quran
            #if !STORE
            if LocalMode.offered { ownBuild }
            #endif
            InkGroupTitle("Khutbah")
            Text("An AI from OpenAI translates the khutbah. It can make mistakes.").padding(.vertical, 8)
            software
        }
        .navigationDestination(item: $licence) { LicenceText(licence: $0) }
    }

    @ViewBuilder private var quran: some View {
        InkGroupTitle("Quran").padding(.top, -22)   // right below the title of the page
        if let mine = QuranIndex.sources[verseLang] { source(Languages.target(verseLang).name, mine) }
        link("https://quranenc.com", "Arabic text", "QuranEnc.com")
        Button { withAnimation(.easeOut(duration: 0.2)) { showAll.toggle() } } label: {
            InkRow(title: "Other languages") {
                InkFold().stroke(InkColor.ink, style: InkGlyph.pen)
                    .frame(width: 12, height: 6)
                    .rotationEffect(.degrees(showAll ? 180 : 0))
                    .padding(.horizontal, 2)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        if showAll { ForEach(others) { l in source(l.name, QuranIndex.sources[l.code]!) } }
        InkHint("We do not change the wording. The translators' footnotes are not shown; you find them at QuranEnc.com. The Arabic text and some translations reached us through quran-json (CC BY-SA 4.0).")
    }

    #if !STORE
    @ViewBuilder private var ownBuild: some View {
        InkLine().padding(.top, 30)
        link("https://hadeethenc.com", "Hadiths", "HadeethEnc.com · Deutsch · Version \(HadithCutter.version)")
        link("https://huggingface.co/mradermacher/Hy-MT3-7B-i1-GGUF", "Translation on the iPhone", "Hy-MT3-7B · Tencent, mradermacher")
    }
    #endif

    @ViewBuilder private var software: some View {
        InkGroupTitle("Software and font")
        text(Licence(name: "llama.cpp", file: "llama-MIT"), "Speech recognition", "llama.cpp · The ggml authors · MIT")
        link("https://www.apache.org/licenses/LICENSE-2.0", "Speech recognition", "TinyASR (Türkçe) · dkaraush, Telegram · Apache 2.0")
        link("https://opensource.org/license/mit", "Speech model", "Silero VAD (Türkçe) · Silero Team · MIT")
        link("https://www.apache.org/licenses/LICENSE-2.0", "Speech model", "Cohere Transcribe 2.0 Nano · Cohere Labs, ggml-org · Apache 2.0")
        text(Licence(name: "Amiri Quran", file: "AmiriQuran-OFL"), "Quran font", "Amiri Quran · The Amiri Project Authors · OFL 1.1")
        text(Licence(name: "Instrument Sans", file: "InstrumentSans-OFL"), "Font of the app", "Instrument Sans · The Instrument Sans Project Authors · SIL OFL 1.1")
    }

    private func source(_ language: String, _ s: QuranIndex.Source) -> some View {
        Link(destination: s.page) {
            two(Text(verbatim: language), Text(verbatim: "\(s.translator) · QuranEnc.com · ") + Text("Version \(s.version)"))
        }
        .buttonStyle(.plain)
    }

    /// Opens a page in the browser.
    private func link(_ page: String, _ title: LocalizedStringKey, _ line: String) -> some View {
        Link(destination: URL(string: page)!) { two(Text(title), Text(verbatim: line)) }.buttonStyle(.plain)
    }

    /// Opens the licence itself.
    private func text(_ licence: Licence, _ title: LocalizedStringKey, _ line: String) -> some View {
        Button { self.licence = licence } label: { two(Text(title), Text(verbatim: line)) }.buttonStyle(.plain)
    }

    private func two(_ title: Text, _ line: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title.ink(InkRole(size: 18, weight: 400, line: 1.3)).foregroundStyle(InkColor.ink)
            line.ink(InkRole(size: 16, weight: 400, line: 1.35, style: .callout)).foregroundStyle(InkColor.quiet)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .overlay(alignment: .bottom) { InkLine() }
        .contentShape(Rectangle())
    }
}

/// Points down: more below it.
private struct InkFold: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)])
        return path
    }
}

private struct Licence: Hashable, Identifiable {
    let name: String
    let file: String
    var id: String { file }
}

/// A licence word for word, as it asks for.
private struct LicenceText: View {
    let licence: Licence

    var body: some View {
        InkSubpage(title: Text(verbatim: licence.name)) {
            Text(verbatim: Bundle.main.url(forResource: licence.file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}
