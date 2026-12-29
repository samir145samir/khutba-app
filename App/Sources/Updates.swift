import SwiftUI

/// Is there a newer version, and must it be loaded? The owner decides that for
/// each version in the dashboard (backend/src/updates.ts).
@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()

    struct Answer: Decodable, Equatable {
        let hint: String
        /// The version the hint belongs to.
        let build: Int
        let url: String
    }

    /// Nil without internet or when the server does not answer: then nothing is
    /// shown, and above all nothing is locked.
    @Published private var answer: Answer?
    /// The version whose banner was tapped away. It comes back with the next one.
    @Published private var closed = UserDefaults.standard.integer(forKey: "updateBannerClosed")
    /// Moved on with every check, so that a phone left open notices Friday.
    @Published private var today = Date()

    var link: URL? {
        guard let url = answer.flatMap({ URL(string: $0.url) }), url.scheme == "https",
              ["testflight.apple.com", "apps.apple.com"].contains(url.host() ?? "") else { return nil }
        return url
    }

    /// Never on a Friday, wherever the phone is: nobody stands in the mosque
    /// with a locked app. On that day it is only the banner.
    var must: Bool { answer?.hint == "must" && link != nil && !Self.isFriday(today) }

    var banner: Bool {
        guard let answer, link != nil, !must else { return false }
        return answer.hint == "must" || answer.hint == "banner" && answer.build > closed
    }

    /// A must cannot be tapped away for good, but on a Friday for this time.
    func close() {
        guard let build = answer?.build else { return }
        closed = build
        if answer?.hint == "must" { answer = nil } else { UserDefaults.standard.set(build, forKey: "updateBannerClosed") }
    }

    static func isFriday(_ date: Date) -> Bool { Calendar(identifier: .gregorian).component(.weekday, from: date) == 6 }

    /// Every time the app is opened. Sends the version number, nothing else.
    func check() async {
        today = Date()
        #if DEBUG
        if let hint = UserDefaults.standard.string(forKey: "showUpdate") {
            if UserDefaults.standard.bool(forKey: "showFriday") { today = Date(timeIntervalSince1970: 1_798_801_200) }   // 1 Jan 2027
            answer = Answer(hint: hint, build: 1_000_000, url: "https://testflight.apple.com/join/Dankpd1S")
            return
        }
        // A build from Xcode is always number 1. Only a test says which one it plays.
        let own = UserDefaults.standard.string(forKey: "asBuild")
        #else
        let own = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        #endif
        guard let own, let base = ServerConfig.current().baseURL?.appendingPathComponent("v1/app"),
              var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return }
        comps.queryItems = [URLQueryItem(name: "build", value: own)]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        req.timeoutInterval = 10
        let got = try? await URLSession.shared.data(for: req)
        guard let (data, resp) = got, (resp as? HTTPURLResponse)?.statusCode == 200 else { answer = nil; return }
        answer = try? JSONDecoder().decode(Answer.self, from: data)
    }
}

/// Lies on the start screen, above the tab bar.
struct UpdateBanner: View {
    @ObservedObject private var updates = Updates.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) { words; close }
                    load
                }
                .padding(.trailing, 14)
            } else {
                HStack(spacing: 6) { words; load; close }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.hairline, lineWidth: 0.5))
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        Text("New version available")
            .font(.headline)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var load: some View {
        Button { if let link = updates.link { openURL(link) } } label: {
            Text("Update", comment: "Button: load the new version of the app")
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Theme.button, in: Capsule())
        }
        .buttonStyle(PressScale())
    }

    private var close: some View {
        Button { withAnimation(.easeOut(duration: 0.25)) { updates.close() } } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Close"))
    }
}

/// The owner has said that this version must go. Nothing else can be reached.
struct UpdateScreen: View {
    @ObservedObject private var updates = Updates.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GuideScreen(title: "Time for an update", button: "Update",
                        action: { if let link = updates.link { openURL(link) } }) {
                PrayerRug(fades: true, update: true)
            } details: {
                Text("Then you can go straight on.").font(.title3).foregroundStyle(Theme.text)
                Text("Your archive stays.").foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}
