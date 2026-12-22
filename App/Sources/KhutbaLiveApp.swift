import SwiftUI

@main
struct KhutbaLiveApp: App {
    @StateObject private var session = LiveSession()
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var phase

    private let screenshotDemo = ProcessInfo.processInfo.arguments.contains("-screenshotDemo")

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-skipOnboarding") { UserDefaults.standard.set(true, forKey: "onboarded") }
    }

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(session)
                .overlay { if !screenshotDemo { SplashOverlay() } }
                .fullScreenCover(isPresented: Binding(get: { !onboarded && !screenshotDemo },
                                                      set: { _ in })) {
                    OnboardingView { onboarded = true }
                }
                .task(id: onboarded) {
                    if screenshotDemo { session.loadDemoInstantly(); return }
                    if onboarded { Analytics.appOpened(); await session.start() }
                }
                .onChange(of: phase) {
                    if phase == .active { LocationGate.shared.refresh() }
                    if phase == .active && onboarded && !screenshotDemo {
                        Analytics.appOpened()
                        Task { await session.start() }
                    }
                }
        }
    }
}

enum AppTab: Hashable { case live, library }

/// Two screens: Live and Archive. On iOS 26 the tab bar is Liquid Glass.
struct RootTabs: View {
    @State private var tab: AppTab =
        UserDefaults.standard.string(forKey: "initialTab") == "library" ? .library : .live

    var body: some View {
        TabView(selection: $tab) {
            LiveView()
                .tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
                .tag(AppTab.live)
            LibraryView()
                .tabItem { Label("Archive", systemImage: "books.vertical") }
                .tag(AppTab.library)
        }
        .tint(Theme.accent)
    }
}

/// Shown once. Apple requires that people know their phone may record and
/// send audio for others before it happens.
/// First start: one short screen that says why the location is needed,
/// then the iOS question. Whatever the answer, the app opens afterwards;
/// without the location the start screen shows how to turn it on.
struct OnboardingView: View {
    let done: () -> Void
    @ObservedObject private var gate = LocationGate.shared
    @State private var asked = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GlowLight(raised: false)
            VStack(spacing: 0) {
                Spacer()
                Image(systemName: "location.fill")
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(Theme.text)
                    .frame(width: 112, height: 112)
                    .glassCircle(clear: true)
                Text("So we find your mosque")
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.text)
                    .padding(.top, 28)
                Text("Open Khutbah shows the khutbah of the mosque you are in. For that it needs your location.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 10)
                VStack(alignment: .leading, spacing: 14) {
                    point("building.columns", "It finds the mosque you are in, without searching or codes.")
                    point("hand.raised", "Only while you use the app, never in the background.")
                    point("person.crop.circle.badge.xmark", "Never stored with your name or shared.")
                }
                .padding(.top, 28)
                Spacer()
                Button(action: allow) {
                    Text("Allow location")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.accent, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressScale())
            }
            .padding(24)
        }
        .onChange(of: gate.status) {
            if asked && !gate.undecided { done() }
        }
    }

    private func allow() {
        if gate.undecided { asked = true; gate.ask() } else { done() }
    }

    private func point(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
            Text(text).font(.callout).foregroundStyle(Theme.text)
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
