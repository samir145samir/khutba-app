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
            LiveView()
                .environmentObject(session)
                .fullScreenCover(isPresented: Binding(get: { !onboarded && !screenshotDemo },
                                                      set: { _ in })) {
                    OnboardingView { onboarded = true }
                }
                .task(id: onboarded) {
                    if screenshotDemo { session.loadDemoInstantly(); return }
                    if onboarded { await session.start() }
                }
                .onChange(of: phase) {
                    if phase == .active && onboarded && !screenshotDemo {
                        Task { await session.start() }
                    }
                }
        }
    }
}

/// Shown once. Apple requires that people know their phone may record and
/// send audio for others before it happens.
struct OnboardingView: View {
    let done: () -> Void

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Theme.gold)
                Text("Understand every khutbah")
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.text)
                Text("Open the app in the mosque and follow the Arabic khutbah in English, live. Free for everyone.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondary)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "location.fill").foregroundStyle(Theme.gold).frame(width: 22)
                        Text("Your location is used to find the khutbah in the mosque you are in. It is not stored with your name.")
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "mic.fill").foregroundStyle(Theme.gold).frame(width: 22)
                        Text("If you tap Start recording, your phone listens to the khutbah and sends the audio to our server so it can be translated for everyone there. It never records unless you tap.")
                    }
                }
                .font(.callout)
                .foregroundStyle(Theme.text)
                .padding(16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Spacer()
                Button(action: done) {
                    Text("Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                }
            }
            .padding(24)
        }
    }
}
