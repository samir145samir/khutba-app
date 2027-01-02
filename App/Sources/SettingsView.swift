import SwiftUI
import KhutbaCore

/// The third page of the menu: quiet rows without cards. What leads further in
/// has the whole screen.
struct SettingsView: View {
    private enum Page: Hashable { case language, tv, sources }

    @ObservedObject private var router = Router.shared
    @ObservedObject private var notices = Notices.shared
    @ObservedObject private var push = Push.shared
    #if !STORE
    @ObservedObject private var local = LocalMode.shared
    #endif
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("backendURL") private var backendURL = ""
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    @AppStorage("statsEnabled") private var statsEnabled = false
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("testRun") private var testRun = TestRun.onAtFirst
    /// Server address and test runs: tap the version five times.
    @AppStorage("showTestSettings") private var showTests = TestRun.onAtFirst
    @State private var versionTaps = 0
    @State private var path: [Page] = []
    /// What the page with the languages shows.
    @State private var choice: LanguageChoice?
    @State private var showDownload = false
    /// How much may be sent (SendConsent); asked before the first khutbah.
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    @State private var askToWithdraw = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { pages in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { rows }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 28)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                #if DEBUG
                .task {
                    let d = UserDefaults.standard
                    if d.bool(forKey: "showSources") { path = [.sources]; return }
                    guard d.bool(forKey: "showEndOfPage") || d.bool(forKey: "showNoticeSettings") else { return }
                    try? await Task.sleep(for: .seconds(1))
                    if d.bool(forKey: "showEndOfPage") { pages.scrollTo("sources", anchor: .bottom) }
                    else { pages.scrollTo("notifications", anchor: .top) }
                }
                #endif
            }
            .inkRoomForMenu()
            .inkPaperBehindClock()
            .background(InkColor.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .language: if let choice { LanguagePage(choice: choice) }
                case .tv: TVLinkSheet()
                case .sources: SourcesView()
                }
            }
            .environment(\.showLanguages, { choice = $0; path = [.language] })
        }
        .tint(InkColor.ink)
        .fullScreenCover(isPresented: $showDownload) { DownloadView { showDownload = false } }
        .sheet(isPresented: $askToWithdraw) {
            InkQuestionSheet {
                InkQuestion(title: "Withdraw consent?",
                            text: "Then this phone sends no text and no sound any more. Before your next translation we ask you again. Reading along still works.",
                            yes: "Withdraw",
                            confirm: { askToWithdraw = false; agreedLevel = SendConsent.none },
                            cancel: { askToWithdraw = false })
            }
        }
        .onChange(of: path, initial: true) { hideMenu() }
        .onChange(of: router.tab) { hideMenu() }
    }

    private func hideMenu() {
        if router.tab == .settings { router.hidesMenu = !path.isEmpty }
    }

    @ViewBuilder private var rows: some View {
        Text("Settings").ink(.title).foregroundStyle(InkColor.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 22)
        InkLine()
        LanguageRow(title: String(localized: "Translate into"), languages: Languages.targets, selection: $targetLang)
        KhutbahLanguageSection { showDownload = true }
        #if !STORE
        if LocalMode.offered { LocalModeSection() }
        if SoundCleaning.offered { SoundCleaningSection(title: !LocalMode.offered) }
        #endif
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

    // MARK: Text, TV

    @ViewBuilder private var reading: some View {
        InkGroupTitle("Text size")
        InkTextSizeSlider(scale: $textScale, look: .line)
        // Below, so the slider never moves under the finger. The size the khutbah has (see ItemCard).
        Text("This is how the khutbah looks.")
            .ink(InkRole.live.sized(CGFloat(20 * textScale)))
            .foregroundStyle(InkColor.ink)
            .padding(.bottom, 14)
        InkLine()
        InkSwitchLine("Show original text", isOn: $showArabic)
    }

    @ViewBuilder private var notifications: some View {
        InkGroupTitle("Notifications").id("notifications")
        InkSwitchLine("When the translation stops", isOn: notice(.stopped))
        InkSwitchLine("Fridays at \(Notices.fridayTime)", isOn: notice(.friday))
        InkSwitchLine("Important updates", isOn: Binding(get: { push.isOn }, set: { push.turn($0) }))
        InkHint(notices.status == .denied
                ? "Notifications are off for Open Khutbah in the iPhone settings."
                : "The first two come from your phone. Important updates are sent by us. If you switch them off, we delete the push address.")
    }

    private func notice(_ kind: Notices.Kind) -> Binding<Bool> {
        Binding(get: { notices.isOn(kind) }, set: { notices.turn(kind, $0) })
    }

    @ViewBuilder private var tv: some View {
        InkLine().padding(.top, 30)
        step("TV in the mosque") { path = [.tv]; Analytics.track(.tvLink) }
        InkHint("Shows the translation in large text. Set it up once in the mosque.")
    }

    // MARK: Privacy, help, about

    @ViewBuilder private var privacy: some View {
        InkGroupTitle("Privacy")
        InkSwitchLine("Usage statistics", isOn: $statsEnabled)
            .onChange(of: statsEnabled) { statsAsked = true }
        if agreedLevel > SendConsent.none {
            step("Withdraw consent") { askToWithdraw = true }
        }
        out("Privacy policy", WebPages.privacy)
        InkHint("Counts phones, languages, cities and the mosques where a khutbah starts. No name, nothing of what you read. If off, we count neither your phone nor your mosque when you start a khutbah.")
    }

    @ViewBuilder private var support: some View {
        InkGroupTitle("Help")
        if playsSample {
            step("Play a sample khutbah") {
                // Starts when this page is left (RootTabs, LiveSession.restart).
                UserDefaults.standard.set(true, forKey: "demoMode")
                router.tab = .live
            }
        }
        out("Questions and answers", WebPages.support)
        out("Write to us", WebPages.mail)
    }

    /// The sample belongs to the page that LocalLivePage takes the place of.
    private var playsSample: Bool {
        #if !STORE
        return !local.active
        #else
        return true
        #endif
    }

    @ViewBuilder private var about: some View {
        InkLine().padding(.top, 38)
        InkRow(title: "Version") {
            Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                .foregroundStyle(InkColor.quiet)
        }
        .accessibilityElement(children: .combine)
        .onTapGesture {
            #if !STORE   // the App Store allows no hidden functions
            versionTaps += 1
            if versionTaps >= 5 { versionTaps = 0; showTests.toggle() }
            #endif
        }
        step("Sources and licences") { path = [.sources] }.id("sources")
        InkHint("Quran verses: \(quranSource). An AI translates the khutbah and can make mistakes.")
    }

    /// For the reading language; Arabic has no translator. Without a verified
    /// translation (Polish) the verses are shown in English.
    private var quranSource: String {
        guard targetLang != "ar", let s = QuranIndex.sources[targetLang] ?? QuranIndex.sources["en"] else { return "QuranEnc.com" }
        return "\(s.translator), QuranEnc.com" + (QuranIndex.sources[targetLang] == nil ? " · English" : "")
    }

    @ViewBuilder private var tests: some View {
        InkGroupTitle("Advanced")
        TextField("Server address", text: $backendURL)
            .textInputAutocapitalization(.never)
            .keyboardType(.URL)
            .autocorrectionDisabled()
            .ink(.body)
            .foregroundStyle(InkColor.ink)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { InkLine() }
        InkSwitchLine("Test run (detailed log)", isOn: $testRun)
        if !TestRun.lastFiles.isEmpty {
            ShareLink(items: TestRun.lastFiles) { InkRow("Share last test recording") }.buttonStyle(.plain)
        }
        if TestRun.recentFiles.count > TestRun.lastFiles.count {
            ShareLink(items: TestRun.recentFiles) { InkRow("Share test recordings of the last 3 days") }.buttonStyle(.plain)
        }
        InkHint("For testing: while you record, every step is logged with times and can be followed live on a laptop. The recording is kept on this phone.")
    }

    // MARK: Rows

    private func step(_ title: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { InkRow(title) }.buttonStyle(.plain)
    }

    /// Leads out of the app.
    private func out(_ title: LocalizedStringKey, _ page: URL) -> some View {
        Link(destination: page) { InkRow(title: title) { InkOut() } }.buttonStyle(.plain)
    }
}

/// A row with a switch, and a thin line below it.
struct InkSwitchLine: View {
    let title: Text
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, isOn: Binding<Bool>) { self.title = Text(title); _isOn = isOn }
    init(verbatim title: String, isOn: Binding<Bool>) { self.title = Text(verbatim: title); _isOn = isOn }

    var body: some View {
        Toggle(isOn: $isOn) { title }
            .toggleStyle(InkSwitch())
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { InkLine() }
    }
}
