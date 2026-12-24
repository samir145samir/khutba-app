import SwiftUI
import KhutbaCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("demoMode") private var demoMode = false
    @AppStorage("backendURL") private var backendURL = ""
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @AppStorage("sourceLang") private var sourceLang = "auto"
    @AppStorage("statsEnabled") private var statsEnabled = false
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("testRun") private var testRun = false
    /// Server address and test runs: tap the version five times.
    @AppStorage("showTestSettings") private var showTests = false
    @State private var versionTaps = 0
    @State private var showTV = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Translate into", selection: $targetLang) {
                        ForEach(Languages.targets) { Text(verbatim: $0.name).tag($0.code) }
                    }
                    Picker("Khutbah language", selection: $sourceLang) {
                        ForEach(Languages.sources) { Text(verbatim: $0.name).tag($0.code) }
                    }
                } header: {
                    Text("Languages")
                } footer: {
                    Text("Everyone in the mosque can read in their own language. The khutbah language is used when your phone records; “Detect automatically” works for most khutbahs.")
                }
                Section("Display") {
                    Toggle("Show original text", isOn: $showArabic)
                    VStack(alignment: .leading) {
                        Text("Text size")
                        Slider(value: $textScale, in: 0.8...2.4, step: 0.1) { Text("Text size") }
                        Text("This is how the khutbah looks.").font(.system(size: 18 * textScale, weight: .medium))
                    }
                }
                Section {
                    Button { showTV = true; Analytics.track(.tvLink) } label: { Label("TV in the mosque", systemImage: "tv") }
                        .foregroundStyle(Theme.text)
                } header: {
                    Text("For mosques")
                } footer: {
                    Text("Shows the translation in large text in the prayer hall. Set it up once while you are in the mosque.")
                }
                Section {
                    Link("Privacy policy", destination: WebPages.privacy)
                    Toggle("Usage statistics", isOn: $statsEnabled)
                        .onChange(of: statsEnabled) { statsAsked = true }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Counts how many phones read along, in which languages and cities, and in which mosque a khutbah starts. No name, no account, nothing of what you read. As long as this is off, neither your phone nor the mosque where you start a khutbah is counted.")
                }
                Section {
                    Toggle("Demo mode", isOn: $demoMode)
                } footer: {
                    Text("Plays a sample khutbah without using the microphone.")
                }
                if showTests { Section {
                    TextField("Server address", text: $backendURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    Toggle("Test run (detailed log)", isOn: $testRun)
                    if let rec = TestRun.lastRecording {
                        ShareLink(item: rec) { Label("Share last test recording", systemImage: "waveform") }
                    }
                } header: {
                    Text("Advanced")
                } footer: {
                    Text("For testing: while you record, every step is logged with times and can be followed live on a laptop. The recording is kept on this phone.")
                } }
                Section("Help") {
                    Link("Questions and answers", destination: WebPages.support)
                    Link("Write to us", destination: WebPages.mail)
                }
                Section("About") {
                    Text("Quran text and the verified Quran translations come from QuranEnc (Russian: Elmir Kuliev via Tanzil) and are stored on your phone. Translations of the khutbah itself are made by AI and can contain mistakes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                        .contentShape(Rectangle())
                        .onTapGesture {
                            #if !STORE   // the App Store allows no hidden functions
                            versionTaps += 1
                            if versionTaps >= 5 { versionTaps = 0; showTests.toggle() }
                            #endif
                        }
                }
            }
            .scrollContentBackground(.hidden)
            .sheet(isPresented: $showTV) { TVLinkSheet() }
            .background(Theme.background)
            .tint(Theme.accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
