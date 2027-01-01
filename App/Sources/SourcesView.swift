import KhutbaCore
import SwiftUI

/// Where the verses, the speech recognition and the font come from. The same
/// list as on openkhutbah.com/sources (backend/src/legal.ts).
struct SourcesView: View {
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @State private var showAll = false

    /// The language the verses are shown in: English where there is no verified translation.
    private var verseLang: String { targetLang == "ar" || QuranIndex.sources[targetLang] != nil ? targetLang : "en" }
    private var others: [AppLanguage] { Languages.targets.filter { $0.code != verseLang && QuranIndex.sources[$0.code] != nil } }

    var body: some View {
        Form {
            Group {
                Section {
                    if let mine = QuranIndex.sources[verseLang] { source(Languages.target(verseLang).name, mine) }
                    Link(destination: URL(string: "https://quranenc.com")!) {
                        two("Arabic text", Text(verbatim: "QuranEnc.com"))
                    }
                    Button { withAnimation { showAll.toggle() } } label: {
                        HStack {
                            Text("Other languages").foregroundStyle(Theme.text)
                            Spacer()
                            Image(systemName: showAll ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.tertiary).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    if showAll { ForEach(others) { l in source(l.name, QuranIndex.sources[l.code]!) } }
                } header: {
                    Text("Quran")
                } footer: {
                    Text("We do not change the wording. The translators' footnotes are not shown; you find them at QuranEnc.com. The Arabic text and some translations reached us through quran-json (CC BY-SA 4.0).")
                        .foregroundStyle(Theme.secondary)
                }
                #if !STORE
                if LocalMode.offered {
                    Section {
                        Link(destination: URL(string: "https://hadeethenc.com")!) {
                            two("Hadiths", Text(verbatim: "HadeethEnc.com · Deutsch · Version \(HadithCutter.version)"))
                        }
                        Link(destination: URL(string: "https://huggingface.co/mradermacher/Hy-MT3-7B-i1-GGUF")!) {
                            two("Translation on the iPhone", Text(verbatim: "Hy-MT3-7B · Tencent, mradermacher"))
                        }
                    }
                }
                #endif
                Section {
                    Text("An AI from OpenAI translates the khutbah. It can make mistakes.").foregroundStyle(Theme.text)
                } header: {
                    Text("Khutbah")
                }
                Section {
                    NavigationLink { LicenceText(name: "llama.cpp", file: "llama-MIT") } label: {
                        two("Speech recognition", Text(verbatim: "llama.cpp · The ggml authors · MIT"))
                    }
                    Link(destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!) {
                        two("Speech recognition", Text(verbatim: "TinyASR (Türkçe) · dkaraush, Telegram · Apache 2.0"))
                    }
                    Link(destination: URL(string: "https://opensource.org/license/mit")!) {
                        two("Speech model", Text(verbatim: "Silero VAD (Türkçe) · Silero Team · MIT"))
                    }
                    Link(destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!) {
                        two("Speech model", Text(verbatim: "Cohere Transcribe 2.0 Nano · Cohere Labs, ggml-org · Apache 2.0"))
                    }
                    NavigationLink { LicenceText(name: "Amiri Quran", file: "AmiriQuran-OFL") } label: {
                        two("Quran font", Text(verbatim: "Amiri Quran · The Amiri Project Authors · OFL 1.1"))
                    }
                } header: {
                    Text("Software and font")
                }
            }
            .listRowBackground(Theme.card)
            .listRowSeparatorTint(Theme.hairline)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tint(Theme.accent)
        .navigationTitle("Sources and licences")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ language: String, _ s: QuranIndex.Source) -> some View {
        Link(destination: s.page) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: language).foregroundStyle(Theme.text)
                (Text(verbatim: "\(s.translator) · QuranEnc.com · ") + Text("Version \(s.version)"))
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 2)
        }
    }

    private func two(_ title: LocalizedStringKey, _ line: Text) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).foregroundStyle(Theme.text)
            line.font(.footnote).foregroundStyle(Theme.secondary)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 2)
    }
}

/// A licence word for word, as it asks for.
private struct LicenceText: View {
    let name: String
    let file: String

    var body: some View {
        ScrollView {
            Text(verbatim: Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
                .font(.footnote.monospaced())
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
                .padding(20)
        }
        .background(Theme.background)
        .navigationTitle(Text(verbatim: name))
        .navigationBarTitleDisplayMode(.inline)
    }
}
