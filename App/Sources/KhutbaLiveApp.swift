import KhutbaCore
import SwiftUI

@main
struct KhutbaLiveApp: App {
    init() {
        // The words of the app itself, from the second start on, on every iPhone in German.
        UserDefaults.standard.set(["de"], forKey: "AppleLanguages")
    }

    var body: some Scene {
        // Private test build (branch claude/project-thread-n72gom, never on main):
        // only the khutbah on the phone, nothing of the app and no server.
        WindowGroup { LocalRoot() }
    }
}

enum AppTab: Hashable { case live, library }

/// Two screens: Live and Archive. On iOS 26 the tab bar is Liquid Glass.
struct RootTabs: View {
    @ObservedObject private var router = Router.shared
    @ObservedObject private var updates = Updates.shared
    @EnvironmentObject private var session: LiveSession

    var body: some View {
        TabView(selection: $router.tab) {
            LiveView()
                .tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
                .tag(AppTab.live)
            LibraryView()
                .tabItem { Label("Archive", systemImage: "books.vertical") }
                .tag(AppTab.library)
        }
        .tint(Theme.accent)
        .accessibilityHidden(router.question != nil || locked)
        .overlay {
            Group {
                if let question = router.question, question != .language {
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.6).ignoresSafeArea().accessibilityHidden(true)
                        Group {
                            switch question {
                            case .language: EmptyView()   // fills the screen, see below
                            case .download: DownloadCard(speech: SpeechModel.current?.package ?? .arabic, load: { answer(true) }, notNow: { answer(false) })
                            case .notices: NoticesCard(next: askForNotices)
                            }
                        }
                        .transition(.move(edge: .bottom))
                    }
                    .transition(.opacity)
                }
            }
            // While the card slides away, the tabs below it can be tapped already.
            .allowsHitTesting(router.question != nil)
        }
        .overlay {
            if router.question == .language { LanguageQuestion(answer: chose).transition(.move(edge: .bottom)) }
        }
        .overlay { if locked { UpdateScreen().transition(.opacity) } }
        .animation(.easeOut(duration: 0.25), value: locked)
    }

    /// Never while a khutbah runs here, is read or can be taken up again, and
    /// not before a search has shown that there is none.
    private var locked: Bool { updates.must && session.mayLock }

    private func answer(_ yes: Bool) { answered { SpeechModel.current?.answer(yes) } }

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

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            LocationPrimerView {
                if gate.undecided { asked = true; gate.ask() } else { done() }
            }
        }
        .onChange(of: gate.status) {
            if asked && !gate.undecided { done() }
        }
    }
}

/// Continues the launch screen: the same logo on black, then it fades
/// away into the app, like the big apps do.
struct SplashOverlay: View {
    @State private var gone = false
    @State private var removed = false

    var body: some View {
        if !removed {
            ZStack {
                Color.black.ignoresSafeArea()
                Image("LaunchLogo")
                    .scaleEffect(gone ? 1.08 : 1)
            }
            .ignoresSafeArea()
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(!gone)
            .task {
                try? await Task.sleep(for: .milliseconds(450))
                withAnimation(.easeOut(duration: 0.45)) { gone = true }
                try? await Task.sleep(for: .milliseconds(500))
                removed = true
            }
        }
    }
}
