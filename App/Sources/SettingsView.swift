import SwiftUI
import KhutbaCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("demoMode") private var demoMode = false
    @AppStorage("backendURL") private var backendURL = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Display") {
                    Toggle("Show Arabic text", isOn: $showArabic)
                    VStack(alignment: .leading) {
                        Text("Text size")
                        Slider(value: $textScale, in: 0.8...1.6, step: 0.1)
                    }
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
                    Text("Quran text and the Saheeh International translation come from QuranEnc and are stored on your phone. Translations of the khutbah itself are made by AI and can contain mistakes.")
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
