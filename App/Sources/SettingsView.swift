import SwiftUI
import KhutbaCore

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var notices = Notices.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("backendURL") private var backendURL = ""
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @AppStorage("sourceLang") private var sourceLang = "ar"
    @AppStorage("statsEnabled") private var statsEnabled = false
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("testRun") private var testRun = TestRun.onAtFirst
    /// Server address and test runs: tap the version five times.
    @AppStorage("showTestSettings") private var showTests = TestRun.onAtFirst
    @State private var versionTaps = 0
    @State private var showTV = false
    /// How much may be sent (SendConsent); asked before the first khutbah.
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    @State private var askToWithdraw = false
    #if DEBUG
    @State private var showSources = UserDefaults.standard.bool(forKey: "showSources")
    #endif
    /// The preview has the size the khutbah has (see ItemCard).
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        NavigationStack {
            ScrollViewReader { pages in
                Form {
                    Group {
                        languages
                        PhoneWritesSection(isArabic: isArabic)
                        reading
                        notifications
                        tv
                        privacy
                        support
                        about
                        #if !STORE   // also when it was switched on in a build of our own
                        if showTests { tests }
                        #endif
                    }
                    .listRowBackground(Theme.card)
                    .listRowSeparatorTint(Theme.hairline)
                }
                .environment(\.defaultMinListRowHeight, 50)
                .listSectionSpacing(24)
                .scrollContentBackground(.hidden)
                #if DEBUG
                .task {
                    let d = UserDefaults.standard
                    guard d.bool(forKey: "showEndOfPage") || d.bool(forKey: "showNoticeSettings") else { return }
                    try? await Task.sleep(for: .seconds(1))
                    if d.bool(forKey: "showEndOfPage") { pages.scrollTo("sources", anchor: .bottom) }
                    else { pages.scrollTo("notifications", anchor: .top) }
                }
                .navigationDestination(isPresented: $showSources) { SourcesView() }
                #endif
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

    // MARK: Languages

    private var languages: some View {
        Section {
            Group {
                LanguageRow(title: String(localized: "Translate into"), languages: Languages.targets, selection: $targetLang)
                LanguageRow(title: String(localized: "Khutbah language"), languages: Languages.sources,
                            selection: Binding(get: { Languages.source(sourceLang).code }, set: { sourceLang = $0 }))
            }
            .listRowInsets(EdgeInsets())   // the row has its own margins, so all of it can be tapped
        } footer: {
            footer(isArabic ? "The khutbah language only matters when your phone listens."
                   : "In this language your phone cannot write the text itself. The sound goes through our server to OpenAI in the USA and to Cloudflare.")
        }
    }

    private var isArabic: Bool { Languages.source(sourceLang).code == "ar" }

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

    private var notifications: some View {
        Section {
            Toggle("When the translation stops", isOn: notice(.stopped)).foregroundStyle(Theme.text)
            Toggle("Fridays at \(Notices.fridayTime)", isOn: notice(.friday)).foregroundStyle(Theme.text)
        } header: {
            Text("Notifications").id("notifications")
        } footer: {
            footer(notices.status == .denied
                   ? "Notifications are off for Open Khutbah in the iPhone settings."
                   : "Both are on as soon as you allow notifications. They come from your phone, not from our server.")
        }
    }

    private func notice(_ kind: Notices.Kind) -> Binding<Bool> {
        Binding(get: { notices.isOn(kind) }, set: { notices.turn(kind, $0) })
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
            if agreedLevel > SendConsent.none {
                action("Withdraw consent") { askToWithdraw = true }
                    .confirmationDialog("Withdraw consent?", isPresented: $askToWithdraw, titleVisibility: .visible) {
                        Button("Withdraw", role: .destructive) { agreedLevel = SendConsent.none }
                    } message: {
                        Text("Then this phone sends no text and no sound any more. Before your next translation we ask you again. Reading along still works.")
                    }
            }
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
            NavigationLink { SourcesView() } label: { Text("Sources and licences").foregroundStyle(Theme.text) }
                .id("sources")
        } footer: {
            footer("Quran verses: \(quranSource). An AI translates the khutbah and can make mistakes.")
        }
    }

    /// For the reading language; Arabic has no translator. Without a verified
    /// translation (Polish) the verses are shown in English.
    private var quranSource: String {
        guard targetLang != "ar", let s = QuranIndex.sources[targetLang] ?? QuranIndex.sources["en"] else { return "QuranEnc.com" }
        return "\(s.translator), QuranEnc.com" + (QuranIndex.sources[targetLang] == nil ? " · English" : "")
    }

    private var tests: some View {
        Section {
            TextField("Server address", text: $backendURL)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .autocorrectionDisabled()
            Toggle("Test run (detailed log)", isOn: $testRun)
            if !TestRun.lastFiles.isEmpty {
                ShareLink(items: TestRun.lastFiles) { Label("Share last test recording", systemImage: "waveform") }
            }
            if TestRun.recentFiles.count > TestRun.lastFiles.count {
                ShareLink(items: TestRun.recentFiles) { Label("Share test recordings of the last 3 days", systemImage: "square.stack") }
            }
        } header: {
            Text("Advanced")
        } footer: {
            footer("For testing: while you record, every step is logged with times and can be followed live on a laptop. The recording is kept on this phone.")
        }
    }

    // MARK: Rows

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

/// The phone writes the text itself. A view of its own: every megabyte of the
/// download draws only this section anew, not all settings.
private struct PhoneWritesSection: View {
    let isArabic: Bool
    @ObservedObject private var speech = SpeechModel.shared
    @State private var askToDelete = false

    var body: some View {
        if isArabic || speech.wanted { section }
    }

    private var section: some View {
        Section {
            Toggle(isOn: Binding(get: { speech.wanted }, set: { speech.turn($0) })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your phone writes the text")
                        .foregroundStyle(speech.state == .tooOld && speech.tooWeak ? Theme.tertiary : Theme.text)
                    if let line = speech.state == .ready ? Text("Ready") : speech.stateLine {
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
            if speech.state == .waitingForWiFi { action("Use mobile data") { speech.useMobileData() } }
            if speech.state == .failed { action("Try again") { speech.tryAgain() } }
            if !speech.wanted && speech.hasFiles {
                Button("Delete download (473 MB)", role: .destructive) { askToDelete = true }
                    .confirmationDialog("Delete the download?", isPresented: $askToDelete, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { speech.deleteFiles() }
                    } message: {
                        Text("To translate Arabic khutbahs with this phone, you would have to load 473 MB again.")
                    }
            }
        } header: {
            Text("Arabic khutbahs")
        } footer: {
            footer(phoneFooter)
        }
    }

    private var phoneFooter: LocalizedStringKey {
        if speech.state == .tooOld && !speech.tooWeak { return "Your phone was too slow in the test. You can try again." }
        if speech.state == .tooOld { return "This needs an iPhone 13 or later. Reading along works as always." }
        guard speech.wanted else { return "Needed to translate Arabic khutbahs with this phone: one download of 473 MB. Reading along works without it." }
        guard speech.state == .ready else { return "Open the app once more after the download." }
        return "The sound of Arabic khutbahs never leaves your phone. If it gets too hot or too slow, the text pauses or comes later."
    }
}

/// The system grey is too weak on sage.
private func footer(_ text: LocalizedStringKey) -> some View { Text(text).foregroundStyle(Theme.secondary) }

private func action(_ title: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
    Button(action: act) { Text(title).foregroundStyle(Theme.accent) }
}
