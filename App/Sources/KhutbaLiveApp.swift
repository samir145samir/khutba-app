import SwiftUI

@main
struct KhutbaLiveApp: App {
    @StateObject private var session = LiveSession()

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoMode") { UserDefaults.standard.set(true, forKey: "demoMode") }
    }

    var body: some Scene {
        WindowGroup {
            LiveView()
                .environmentObject(session)
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("-screenshotDemo") {
                        session.loadDemoInstantly()
                    }
                }
        }
    }
}
