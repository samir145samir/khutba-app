import Foundation
import KhutbaCore

/// Usage statistics, off until the person agrees. Sends only counts the server adds up:
/// "opened today" with a rough come-back category, and which features were
/// used. Nothing about the person, no location, no text of the khutbah.
/// Can be changed in Settings.
enum Analytics {

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "statsEnabled") as? Bool ?? false
    }

    /// Once a day: tells the server the app was used, and whether this phone
    /// is new, was here this week, last week, 2–4 weeks ago or longer ago.
    /// The phone works this out itself; the server never links two days.
    static func appOpened() {
        // Without consent nothing is remembered on the phone either.
        guard enabled else { return }
        let defaults = UserDefaults.standard
        let today = dayString(Date())
        guard defaults.string(forKey: "statsLastPing") != today else { return }
        let last = defaults.object(forKey: "statsLastActive") as? Date
        defaults.set(Date(), forKey: "statsLastActive")
        defaults.set(today, forKey: "statsLastPing")
        send([
            "type": "open",
            "retention": Retention.category(lastActive: last, now: Date()),
            "platform": "ios",
            "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            "ui": Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "",
        ])
    }

    /// For the weekly come-back count: did this phone read along last week?
    /// Worked out on the phone ("last_week", "earlier", "same_week", "first");
    /// the server only adds up the categories, it never links two weeks.
    static func readWeekCategory(now: Date = Date()) -> String {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        func key(_ d: Date) -> String {
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
            return "\(c.yearForWeekOfYear ?? 0)-\(c.weekOfYear ?? 0)"
        }
        let defaults = UserDefaults.standard
        let thisWeek = key(now)
        let lastWeek = key(cal.date(byAdding: .day, value: -7, to: now) ?? now)
        let stored = defaults.string(forKey: "statsLastReadWeek")
        let category: String
        switch stored {
        case nil: category = "first"
        case thisWeek: category = defaults.string(forKey: "statsReadWeekCategory") ?? "same_week"
        case lastWeek: category = "last_week"
        default: category = "earlier"
        }
        if stored != thisWeek {
            defaults.set(thisWeek, forKey: "statsLastReadWeek")
            defaults.set(category, forKey: "statsReadWeekCategory")
        }
        return category
    }

    /// A feature was used (manuscript saved, shared, feedback ...).
    static func track(_ event: Event) {
        guard enabled else { return }
        send(["type": event.rawValue])
    }

    enum Event: String {
        case manuscriptSaved = "manuscript_saved"
        case sharedPDF = "shared_pdf"
        case sharedText = "shared_text"
        case sharedLink = "shared_link"
        case tvLink = "tv_link"
        case summaryViewed = "summary_viewed"
        case feedbackUp = "feedback_up"
        case feedbackDown = "feedback_down"
        case mosqueReport = "mosque_report"
    }

    private static func dayString(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    private static func send(_ body: [String: Any]) {
        let config = ServerConfig.current()
        guard let url = config.baseURL?.appendingPathComponent("v1/event"),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = data
        URLSession.shared.dataTask(with: req).resume()
    }
}
