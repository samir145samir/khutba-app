import SwiftUI
import KhutbaCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var speech = SpeechModel.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("backendURL") private var backendURL = ""
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @AppStorage("sourceLang") private var sourceLang = "auto"
    @AppStorage("soundIfNeeded") private var soundIfNeeded = true
    @AppStorage("statsEnabled") private var statsEnabled = false
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("testRun") private var testRun = false
    /// Server address and test runs: tap the version five times.
    @AppStorage("showTestSettings") private var showTests = false
    @State private var versionTaps = 0
    @State private var showTV = false
    /// The preview has the size the khutbah has (see ItemCard).
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    languages
                    phoneWrites
                    reading
                    tv
                    privacy
                    support
                    about
                    if showTests { tests }
                }
                .listRowBackground(Theme.card)
                .listRowSeparatorTint(Theme.hairline)
            }
            .environment(\.defaultMinListRowHeight, 50)
            .listSectionSpacing(24)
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

    // MARK: Languages

    private var languages: some View {
        Section {
            Picker("Translate into", selection: $targetLang) {
                ForEach(Languages.targets) { Text(verbatim: $0.name).tag($0.code) }
            }
            Picker("Khutbah language", selection: Binding(get: { sourceLang },
                                                          set: { sourceLang = $0; speech.languageChosen() })) {
                ForEach(Languages.sources) { Text(verbatim: $0.name).tag($0.code) }
            }
        } footer: {
            footer("The khutbah language only matters when your phone listens. “Detect automatically” works for most khutbahs.")
        }
    }

    // MARK: The phone writes the text itself

    private var isArabic: Bool { sourceLang == "ar" }

    private var phoneWrites: some View {
        Section {
            Toggle(isOn: Binding(get: { speech.wanted }, set: { speech.turn($0) })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your phone writes the text")
                        .foregroundStyle(speech.state == .tooOld && speech.tooWeak ? Theme.tertiary : Theme.text)
                    if let line = stateLine {
                        line.font(.footnote).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                    if case .loading(let mb) = speech.state {
                        ProgressView(value: Double(min(mb, SpeechModel.megabytes)), total: Double(SpeechModel.megabytes))
                            .padding(.top, 4)
                            .accessibilityHidden(true)
                    }
                }
            }
            .disabled(speech.state == .tooOld && speech.tooWeak)
            if speech.wanted && !isArabic { action("Set khutbah language to Arabic") { speech.setArabic() } }
            if speech.state == .waitingForWiFi { action("Use mobile data") { speech.useMobileData() } }
            if speech.state == .failed { action("Try again") { speech.tryAgain() } }
            if speech.wanted && speech.state == .ready && isArabic {
                Toggle("Send sound if needed", isOn: $soundIfNeeded).foregroundStyle(Theme.text)
            }
            if !speech.wanted && speech.hasFiles {
                Button("Delete download (473 MB)", role: .destructive) { speech.deleteFiles() }
            }
        } header: {
            Text("Arabic khutbahs")
        } footer: {
            footer(phoneFooter)
        }
    }

    /// What the download does now, one sentence each.
    private var stateLine: Text? {
        switch speech.state {
        case .off, .tooOld: return nil
        case .loading(let mb): return Text("\(mb) of 473 MB")
        case .waitingForWiFi: return Text("Waiting for Wi-Fi (473 MB)")
        case .waitingForInternet: return Text("Waiting for internet")
        case .checking: return Text("Checking…")
        case .ready: return isArabic ? Text("Ready") : Text("Paused")
        case .noSpace(let bytes): return Text("Not enough space. Please free up \(bytes.formatted(.byteCount(style: .file))).")
        case .failed: return Text("The download did not work.")
        }
    }

    /// Always says where the sound goes right now.
    private var phoneFooter: LocalizedStringKey {
        if speech.state == .tooOld && !speech.tooWeak { return "Your phone was too slow in the test. You can try again." }
        if speech.state == .tooOld { return "This phone is too old for this. Everything else works as always." }
        guard speech.wanted else {
            return "Then only the text goes to our server, and the sound only if needed. Arabic only, one download of 473 MB."
        }
        guard isArabic else { return "Paused: this works only for Arabic. Right now the sound goes to our server." }
        guard speech.state == .ready else { return "Until it is ready, the sound goes to our server as before. Open the app once more after the download." }
        return soundIfNeeded
            ? "If your phone gets too hot, too slow or is in Low Power Mode, it sends the sound to our server until it can go on by itself. It also sends short parts it did not understand."
            : "The sound stays on your phone. If it gets too hot or too slow, the text pauses or comes later."
    }

    // MARK: Text, TV

    private var reading: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Text(verbatim: "A").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                    Slider(value: $textScale, in: 0.8...2.4) { Text("Text size") }
                    Text(verbatim: "A").font(.system(size: 28, weight: .semibold)).accessibilityHidden(true)
                }
                // Below, so the slider never moves under the finger.
                Text("This is how the khutbah looks.").font(.system(size: 20 * unit * textScale, weight: .medium))
            }
            .foregroundStyle(Theme.text)
            .padding(.vertical, 4)
            Toggle("Show original text", isOn: $showArabic).foregroundStyle(Theme.text)
        }
    }

    private var tv: some View {
        Section {
            Button { showTV = true; Analytics.track(.tvLink) } label: { row("TV in the mosque", "chevron.forward") }
        } footer: {
            footer("Shows the translation in large text. Set it up once in the mosque.")
        }
    }

    // MARK: Privacy, help, about

    private var privacy: some View {
        Section {
            Toggle("Usage statistics", isOn: $statsEnabled)
                .foregroundStyle(Theme.text)
                .onChange(of: statsEnabled) { statsAsked = true }
            Link(destination: WebPages.privacy) { row("Privacy policy", "arrow.up.forward") }
        } header: {
            Text("Privacy")
        } footer: {
            footer("Counts phones, languages, cities and the mosques where a khutbah starts. No name, nothing of what you read. If off, we count neither your phone nor your mosque when you start a khutbah.")
        }
    }

    private var support: some View {
        Section {
            Button {
                // Starts when this sheet is gone (LiveSession.restart).
                UserDefaults.standard.set(true, forKey: "demoMode")
                dismiss()
            } label: { Text("Play a sample khutbah").foregroundStyle(Theme.text) }
            Link(destination: WebPages.support) { row("Questions and answers", "arrow.up.forward") }
            Link(destination: WebPages.mail) { row("Write to us", "arrow.up.forward") }
        } header: {
            Text("Help")
        }
    }

    private var about: some View {
        Section {
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                .foregroundStyle(Theme.text)
                .contentShape(Rectangle())
                .onTapGesture {
                    #if !STORE   // the App Store allows no hidden functions
                    versionTaps += 1
                    if versionTaps >= 5 { versionTaps = 0; showTests.toggle() }
                    #endif
                }
        } footer: {
            footer("Quran text and verified translations: QuranEnc (Russian: Elmir Kuliev via Tanzil). An AI translates the khutbah and can make mistakes.")
        }
    }

    private var tests: some View {
        Section {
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
            footer("For testing: while you record, every step is logged with times and can be followed live on a laptop. The recording is kept on this phone.")
        }
    }

    // MARK: Rows

    /// The system grey is too weak on sage.
    private func footer(_ text: LocalizedStringKey) -> some View { Text(text).foregroundStyle(Theme.secondary) }

    private func action(_ title: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).foregroundStyle(Theme.accent) }
    }

    private func row(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.text)
            Spacer()
            Image(systemName: symbol).font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.tertiary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}
