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
    @AppStorage("statsEnabled") private var statsEnabled = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Translate into", selection: $targetLang) {
                        ForEach(Languages.targets) { Text($0.label).tag($0.code) }
                    }
                    Picker("Khutbah language", selection: $sourceLang) {
                        ForEach(Languages.sources) { Text($0.label).tag($0.code) }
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
                        Slider(value: $textScale, in: 0.8...1.6, step: 0.1)
                    }
                }
                Section {
                    Toggle("Anonymous statistics", isOn: $statsEnabled)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Helps us see how many people read along, in which languages and cities. Counted anonymously: no name, no account, never where your phone is, never what you read. Recordings are not stored.")
                }
                Section {
                    Toggle("Demo mode", isOn: $demoMode)
                } footer: {
                    Text("Plays a sample khutbah without using the microphone.")
                }
                Section("Advanced") {
                    TextField("Server address", text: $backendURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                }
                Section("About") {
                    Text("Quran text and the verified Quran translations come from QuranEnc (Russian: Elmir Kuliev via Tanzil) and are stored on your phone. Translations of the khutbah itself are made by AI and can contain mistakes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
