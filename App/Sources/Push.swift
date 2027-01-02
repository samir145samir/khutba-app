import SwiftUI
import UIKit

/// "Important updates": notifications the owner writes in the dashboard
/// (backend/src/push.ts). Unlike the other two they come from the server, so
/// the person is asked once, and the server only knows phones that said yes:
/// their push address, the language, the version, and whether the speech
/// recognition is loaded.
@MainActor
final class Push: ObservableObject {
    static let shared = Push()

    @Published private(set) var wanted = UserDefaults.standard.bool(forKey: "pushWanted")
    private let d = UserDefaults.standard
    private enum Key { static let wanted = "pushWanted", asked = "pushAsked", token = "pushToken", told = "pushTold", at = "pushToldAt" }
    /// From the link in the dashboard: this is the owner's phone.
    private var link: String?
    private var busy = false, again = false

    private init() {}

    /// Once, and only somebody who gets notifications at all.
    var shouldAsk: Bool {
        #if DEBUG   // the build's tests are only asked for the picture
        guard d.bool(forKey: "askUpdates") else { return false }
        #endif
        return Notices.shared.allowed && !wanted && !d.bool(forKey: Key.asked)
    }

    var isOn: Bool { wanted && Notices.shared.allowed }

    func answer(_ yes: Bool) {
        d.set(true, forKey: Key.asked)
        set(yes)
    }

    /// The switch in Settings.
    func turn(_ on: Bool) {
        d.set(true, forKey: Key.asked)
        set(on)
        guard on, !Notices.shared.allowed else { return }
        if Notices.shared.status == .notDetermined {
            Task { await Notices.shared.ask(); refresh() }
        } else {
            LocationGate.shared.openSettings()   // iOS asks only once
        }
    }

    private func set(_ on: Bool) {
        wanted = on
        d.set(on, forKey: Key.wanted)
        refresh()
    }

    /// At every start and whenever the app comes back. Whoever has forbidden
    /// notifications in the iPhone's settings is taken off the list as well.
    func refresh() {
        if isOn {
            UIApplication.shared.registerForRemoteNotifications()   // answers with got()
        } else if d.string(forKey: Key.token) != nil, Notices.shared.status != nil {
            UIApplication.shared.unregisterForRemoteNotifications()
            Task { await tell() }
        }
    }

    /// Apple's address of this app on this phone. It can change.
    func got(_ token: String) {
        guard isOn else { return }
        Task { await tell(token) }
    }

    /// openkhutbah://push?link=... from the dashboard, opened on this phone.
    func open(_ url: URL) {
        guard url.scheme == "openkhutbah", url.host() == "push",
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "link" })?.value else { return }
        link = code
        // Anybody can make such a link: it never switches anything on.
        refresh()
    }

    /// Tells the server, and again at the next start if it could not be reached.
    private func tell(_ new: String? = nil) async {
        #if DEBUG
        // A build from Xcode gets addresses of Apple's test service, which our server does not use.
        guard d.bool(forKey: "tellPush") else { return }
        #endif
        if busy { again = true; return }
        busy = true
        defer {
            busy = false
            if again { again = false; refresh() }
        }
        let old = d.string(forKey: Key.token)
        guard isOn, let token = new else {
            guard !isOn, let old, await post("off", ["token": old]) else { return }
            for key in [Key.token, Key.told, Key.at] { d.removeObject(forKey: key) }
            return
        }
        let own = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        var body: [String: Any] = ["token": token, "lang": Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)) } ?? "en",
                                   "build": own.flatMap { Int($0) } ?? 1]
        if let loaded = SpeechModel.loaded { body["model"] = loaded }
        // Nothing new: once a week, so that the server knows the phone is still there.
        let now = "\(token) \(body["lang"]!) \(body["build"]!) \(body["model"] ?? "-")"
        if link == nil, d.string(forKey: Key.told) == now, Date().timeIntervalSince1970 - d.double(forKey: Key.at) < 7 * 86_400 { return }
        if let old, old != token { body["old"] = old }
        let code = link
        if let code { body["link"] = code }
        // Kept before it is sent: if the answer gets lost, it can still be taken back.
        if old == nil { d.set(token, forKey: Key.token) }
        guard await post("on", body) else { return }
        if link == code { link = nil }
        d.set(token, forKey: Key.token)
        d.set(now, forKey: Key.told)
        d.set(Date().timeIntervalSince1970, forKey: Key.at)
        if !isOn { again = true }   // switched off meanwhile
    }

    private func post(_ what: String, _ body: [String: Any]) async -> Bool {
        let config = ServerConfig.current()
        guard let url = config.baseURL?.appendingPathComponent("v1/push/\(what)") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.token.isEmpty { req.setValue(config.token, forHTTPHeaderField: "X-App-Token") }
        // No device number: the server is not to know which phone this is.
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }
}

/// Once, for everybody who gets notifications already.
struct UpdatesCard: View {
    let answer: (Bool) -> Void

    var body: some View {
        RugCard(title: "Also for important updates?",
                text: "Then we write to you when you need to load something before Friday. For this we store a push address of your iPhone.") {
            PrayerRug(bell: true)
        } answers: {
            Button { answer(true) } label: { Text("Yes, write to me").lineLimit(1).minimumScaleFactor(0.6) }
                .buttonStyle(MainButton())
            Button { answer(false) } label: { Text("No thanks").lineLimit(1).minimumScaleFactor(0.6) }
                .buttonStyle(MainButton(color: Theme.quietButton, text: Theme.text))
        }
    }
}
