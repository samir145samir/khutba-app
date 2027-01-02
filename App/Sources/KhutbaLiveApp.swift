import KhutbaCore
import SwiftUI

@main
struct KhutbaLiveApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var session = LiveSession()
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var phase
    #if !STORE
    @ObservedObject private var local = LocalMode.shared
    #endif

    private let screenshotDemo = ProcessInfo.processInfo.arguments.contains("-screenshotDemo")

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-skipOnboarding") { UserDefaults.standard.set(true, forKey: "onboarded") }
        let d = UserDefaults.standard
        // The sample khutbah never stays on: on Friday it would run instead of the imam.
        d.removeObject(forKey: "demoMode")
        d.set(SendConsent.migrated(given: d.integer(forKey: "agreedLevel"), oldYes: d.bool(forKey: "agreedToSend")), forKey: "agreedLevel")
        d.removeObject(forKey: "agreedToSend")   // or a withdrawn consent would come back
        _ = SpeechDownload.shared   // a download goes on by itself
        #if !STORE
        if LocalMode.offered { _ = LocalModel.shared }
        #endif
        _ = LockCard.shared      // takes away a card from before
    }

    /// The khutbah is translated on this iPhone: no search, no server.
    private var onPhoneOnly: Bool {
        #if !STORE
        return local.active
        #else
        return false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if onboarded || screenshotDemo { RootTabs().transition(.opacity) }
                else { OnboardingView { withAnimation(.easeOut(duration: 0.35)) { onboarded = true } }.transition(.opacity) }
            }
                .environmentObject(session)
                .overlay { if !screenshotDemo { SplashOverlay() } }
                .task { await Updates.shared.check() }
                .onOpenURL { Push.shared.open($0) }
                .task(id: onboarded) {
                    if screenshotDemo { session.loadDemoInstantly(); return }
                    #if DEBUG
                    if UserDefaults.standard.string(forKey: "speechBench") != nil { await SpeechBench.run(); return }
                    #endif
                    if onboarded { Analytics.appOpened(); await session.start() }
                    #if DEBUG
                    if let state = UserDefaults.standard.string(forKey: "showState") { session.show(state: state) }
                    if onboarded { await AppTest.run(session) }
                    #endif
                }
                .onChange(of: onPhoneOnly) {
                    if onPhoneOnly { session.leave() } else { Task { await session.start() } }
                }
                .onChange(of: phase) {
                    #if DEBUG
                    // For the tests: a notification only shows once the app is away.
                    if phase == .background, let kind = UserDefaults.standard.string(forKey: "showNotice").flatMap(Notices.Kind.init) {
                        Notices.shared.show(kind)
                    }
                    #endif
                    if phase == .active {
                        LocationGate.shared.refresh()
                        Notices.shared.withdrawShown()
                        // Open again after iOS had closed it: the start screen says so.
                        if !session.wantsToHost { Notices.shared.withdraw(.stopped) }
                        Task { await Notices.shared.refresh(); Push.shared.refresh() }
                        Task { await Updates.shared.check() }
                    }
                    if phase == .active && onboarded && !screenshotDemo {
                        Analytics.appOpened()
                        Task { await session.foreground() }
                    }
                }
        }
    }
}

enum AppTab: Hashable { case live, library, settings }

extension LiveSession {
    /// The khutbah is on the screen: someone chose to read or record.
    var isOpen: Bool { following || wantsToHost || isDemo }
}

/// "May we count your phone?" Once, after the first khutbah. It lies over the menu.
@MainActor
final class StatsQuestion: ObservableObject {
    static let shared = StatsQuestion()
    @Published var isAsked = false
}

/// Three pages: Live, Archive, Settings, with the menu at the bottom. A page
/// keeps its place while another one is open.
struct RootTabs: View {
    @ObservedObject private var router = Router.shared
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var stats = StatsQuestion.shared
    @EnvironmentObject private var session: LiveSession
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var phase
    /// What the search for a khutbah depends on, as it was when the settings were opened.
    @State private var settingsBefore = ""
    #if !STORE
    @ObservedObject private var local = LocalMode.shared
    #endif

    private let menu: [InkMenu<AppTab>.Item] = [.init(.live, "Live"), .init(.library, "Archive"), .init(.settings, "Settings")]

    var body: some View {
        pages
            .tint(Theme.accent)
            .overlay {
                Group {
                    if showsMenu {
                        InkMenu(items: menu, chosen: $router.tab, onPaper: router.tab != .live).transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard, edges: .bottom)   // the keyboard covers the menu
            }
            .animation(.easeOut(duration: 0.25), value: showsMenu)
            .inkSheet(isPresented: $stats.isAsked, closes: false) { StatsCard() }
            .accessibilityHidden(router.question != nil || locked)
            .overlay {
                Group {
                    if let question = router.question, question != .language {
                        ZStack(alignment: .bottom) {
                            InkColor.shade.ignoresSafeArea().accessibilityHidden(true)
                            Group {
                                switch question {
                                case .language: EmptyView()   // fills the screen, see below
                                case .download: DownloadCard(load: { answer(true) }, notNow: { answer(false) })
                                case .notices: NoticesCard(next: askForNotices)
                                case .updates: UpdatesCard { yes in answered { Push.shared.answer(yes) } }
                                }
                            }
                            .transition(.move(edge: .bottom))
                        }
                        .transition(.opacity)
                    }
                }
                // While the card slides away, the pages below it can be tapped already.
                .allowsHitTesting(router.question != nil)
            }
            .overlay {
                if router.question == .language { LanguageQuestion(answer: chose).transition(.move(edge: .bottom)) }
            }
            .overlay { if locked { UpdateScreen().transition(.opacity) } }
            .animation(.easeOut(duration: 0.25), value: locked)
            .onChange(of: router.tab) { before, _ in
                if router.tab == .settings { settingsBefore = Self.searchSettings }
                guard before == .settings else { return }
                // A khutbah that runs here goes on undisturbed, and no sample may follow it.
                if session.isOpen { UserDefaults.standard.removeObject(forKey: "demoMode") } else if settingsBefore != Self.searchSettings { Task { await session.restart() } }
            }
            // Again when the app comes back: iOS may have taken the pictures meanwhile.
            .task(id: [scheme == .dark, phase == .active, translatesHere]) {
                guard phase == .active, !translatesHere else { return }
                await RugPictures.shared.warm(scale: displayScale, night: scheme == .dark, width: UIScreen.main.bounds.width,
                                              newest: ManuscriptStore.shared.all.map(\.id))
            }
            #if DEBUG
            .onAppear {
                // For the screenshots of the build.
                if UserDefaults.standard.bool(forKey: "showSettings") { router.tab = .settings }
                if UserDefaults.standard.bool(forKey: "showStatsQuestion") { stats.isAsked = true }
            }
            #endif
    }

    /// The bar of iOS stays hidden; the menu of the app lies over the pages.
    private var pages: some View {
        TabView(selection: $router.tab) {
            // Never an `if` right inside a tab: then the menu kept its old mark, or the
            // text of the khutbah did not come (iOS 27.2). The page below empties itself.
            LiveView(isReplaced: translatesHere).overlay { localLive }
                .toolbar(.hidden, for: .tabBar).tag(AppTab.live)
            LibraryView(isReplaced: translatesHere).overlay { localArchive }
                .toolbar(.hidden, for: .tabBar).tag(AppTab.library)
            SettingsView().toolbar(.hidden, for: .tabBar).tag(AppTab.settings)
        }
    }

    @ViewBuilder private var localLive: some View {
        #if !STORE
        if local.active { LocalLivePage() }
        #endif
    }

    @ViewBuilder private var localArchive: some View {
        #if !STORE
        if local.active { LocalArchive() }
        #endif
    }

    private static var searchSettings: String {
        let d = UserDefaults.standard
        return ["targetLang", "sourceLang", "backendURL"].map { d.string(forKey: $0) ?? "" }.joined(separator: "|") + "|\(d.bool(forKey: "demoMode"))"
    }

    private var translatesHere: Bool {
        #if !STORE
        return local.active
        #else
        return false
        #endif
    }

    /// Not while the khutbah is on the screen, nor on a page further in.
    private var showsMenu: Bool { router.tab == .live ? !session.isOpen && !router.liveHidesMenu : !router.hidesMenu }

    /// Never while a khutbah runs here, is read or can be taken up again, and
    /// not before a search has shown that there is none.
    private var locked: Bool { updates.must && session.mayLock && !translatesHere }

    private func answer(_ yes: Bool) { answered { SpeechModel.answer(yes) } }

    private func chose(_ language: String?) {
        answered {
            SpeechModel.answer(language: language)
            // The server hears the language when this phone connects.
            if language != nil { Task { await session.restart() } }
        }
    }

    private func answered(_ act: @escaping @MainActor () -> Void) {
        withAnimation(.spring(duration: 0.35)) { router.question = nil }
        // Asking iOS for the free space can take a moment: the card goes first.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            act()
            // The khutbah comes first; the question comes again at the next start.
            guard !session.following, !session.wantsToHost, !session.isDemo, let next = Router.nextQuestion else { return }
            withAnimation(.spring(duration: 0.45)) { router.question = next }
        }
    }

    private func askForNotices() {
        withAnimation(.spring(duration: 0.35)) { router.question = nil }
        Task { await Notices.shared.ask() }
    }
}

/// First start: the location explainer, then the iOS question. Whatever
/// the answer, the app opens. Before the microphone is used for the first time,
/// ConsentView says where the sound goes.
struct OnboardingView: View {
    let done: () -> Void
    @ObservedObject private var gate = LocationGate.shared
    @State private var asked = false
    @State private var prepared = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            InkColor.paper.ignoresSafeArea()
            LocationPrimerView {
                if gate.undecided { asked = true; gate.ask() } else { done() }
            }
        }
        .onChange(of: gate.status) {
            guard asked && !gate.undecided else { return }
            // The start screen comes with its picture, not before it.
            Task {
                for _ in 0..<30 where !prepared { try? await Task.sleep(for: .milliseconds(100)) }
                done()
            }
        }
        // The tree is unpacked while the person reads here.
        .task {
            let night = scheme == .dark
            await Task.detached(priority: .userInitiated) { _ = InkTreeKit.tree(night: night) }.value
            prepared = true
        }
    }
}

/// Both answers are equally large: nobody is led to one.
private struct StatsCard: View {
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("statsEnabled") private var statsEnabled = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Text("May we count your phone?").ink(.title).accessibilityAddTraits(.isHeader)
        Text("We would like to know how many phones read along, in which languages, cities and mosques. No name, and nothing of what you read. The app works the same without it. You can change this in Settings.")
            .ink(InkRole(size: 17, weight: 400))
            .padding(.top, 14)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { answers }
            } else {
                HStack(spacing: 10) { answers }
            }
        }
        .padding(.top, 24)
    }

    @ViewBuilder private var answers: some View {
        Button("Yes, count it") { answer(true) }.buttonStyle(InkButton(.quiet))
        Button("No") { answer(false) }.buttonStyle(InkButton(.quiet))
    }

    private func answer(_ yes: Bool) {
        statsEnabled = yes
        statsAsked = true
        StatsQuestion.shared.isAsked = false
    }
}

/// Whether the tree of the start screen is still being made.
@MainActor
final class StartPicture {
    static let shared = StartPicture()
    private(set) var isAwaited = false
    private var isDone = false

    func begins() { if !isDone { isAwaited = true } }
    func isThere() { isDone = true; isAwaited = false }
}

/// Continues the launch screen: the same word on paper, then the paper fades
/// away into the app. While the start picture is not ready, the stroke below the word runs.
struct SplashOverlay: View {
    @State private var gone = false
    @State private var removed = false
    @State private var waits = false

    var body: some View {
        if !removed {
            ZStack {
                Color("LaunchBackground").ignoresSafeArea()
                Image("LaunchLogo")
            }
            .ignoresSafeArea()
            .overlay {
                // The red stroke of the logo begins to run, in its own place.
                if waits {
                    InkRunningLine(height: 12)
                        .frame(width: 192)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3)
                        .background(Color("LaunchBackground"))
                        .offset(y: 51.5)
                        .transition(.opacity)
                }
            }
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(!gone)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .milliseconds(450))
                // The first picture is drawn once, and the words find their place: nobody has to watch that.
                let start = StartPicture.shared
                var left = 40
                while start.isAwaited, left > 0 {
                    if left == 38 { withAnimation(.easeOut(duration: 0.3)) { waits = true } }
                    left -= 1
                    try? await Task.sleep(for: .milliseconds(100))
                }
                withAnimation(.easeOut(duration: 0.45)) { gone = true }
                try? await Task.sleep(for: .milliseconds(500))
                removed = true
            }
        }
    }
}
