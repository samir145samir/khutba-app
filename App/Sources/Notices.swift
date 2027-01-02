import SwiftUI
import UserNotifications

/// The notifications the phone makes itself: no push server, and nobody
/// learns who gets them (the owner's own ones: Push.swift). All are on as soon as the person
/// allows notifications; each can be switched off in Settings.
@MainActor
final class Notices: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = Notices()

    enum Kind: String, CaseIterable {
        /// The translation of this phone has stopped (a call, or iOS closed the app).
        case stopped
        /// Fridays before the prayer.
        case friday
        /// The person paused the translation and may have forgotten it.
        case paused
        /// The pause belongs to the first switch.
        fileprivate var offKey: String { "noticeOff-\(self == .paused ? Kind.stopped.rawValue : rawValue)" }
    }

    /// Nil until iOS has answered.
    @Published private(set) var status: UNAuthorizationStatus?
    private let center = UNUserNotificationCenter.current()
    private let d = UserDefaults.standard
    private static let askedKey = "noticesAsked"

    /// Local time, wherever the phone is.
    static let friday = DateComponents(calendar: Calendar(identifier: .gregorian), hour: 11, minute: 30, weekday: 6)
    static var fridayTime: String {
        (Calendar.current.date(bySettingHour: 11, minute: 30, second: 0, of: Date()) ?? Date())
            .formatted(date: .omitted, time: .shortened)
    }

    private override init() {
        super.init()
        center.delegate = self
    }

    /// With the app on the screen only the forgotten pause is worth a banner.
    /// A message of the owner waits in the list.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done(notification.request.identifier == Kind.paused.rawValue ? [.banner, .list]
             : notification.request.trigger is UNPushNotificationTrigger ? .list : [])
    }

    var allowed: Bool { status == .authorized || status == .provisional || status == .ephemeral }

    /// Asked once, after the first start.
    var shouldAsk: Bool {
        #if DEBUG   // the build's tests are only asked for the picture
        guard d.bool(forKey: "askNotices") else { return false }
        #endif
        return status == .notDetermined && !d.bool(forKey: Self.askedKey)
    }

    /// At every start and whenever the app comes back: the person may have
    /// changed something in the iPhone's settings, or the language.
    func refresh() async {
        status = await center.notificationSettings().authorizationStatus
        planFriday()
    }

    func ask() async {
        d.set(true, forKey: Self.askedKey)
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refresh()
    }

    func isOn(_ kind: Kind) -> Bool { allowed && !d.bool(forKey: kind.offKey) }

    /// The switches in Settings.
    func turn(_ kind: Kind, _ on: Bool) {
        objectWillChange.send()
        d.set(!on, forKey: kind.offKey)
        if !on { withdraw(kind); if kind == .stopped { withdraw(.paused) } }
        if status == .notDetermined {
            Task { await ask() }
        } else if on, !allowed {
            LocationGate.shared.openSettings()   // iOS asks only once
        } else {
            planFriday()
        }
    }

    // MARK: Friday

    private func planFriday() {
        guard isOn(.friday) else { withdraw(.friday); return }
        add(.friday, UNCalendarNotificationTrigger(dateMatching: Self.friday, repeats: true))
    }

    // MARK: The translation has stopped

    /// Comes in so many seconds, unless it is put off again or withdrawn. While
    /// the phone hears something it is put off all the time. So it also comes
    /// when iOS has closed the app and nothing of it runs any more.
    func warnOfStop(in seconds: TimeInterval) {
        guard isOn(.stopped) else { return }
        add(.stopped, UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
    }

    func remindOfPause(in seconds: TimeInterval) {
        guard isOn(.paused) else { return }
        add(.paused, UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
    }

    func withdraw(_ kind: Kind) {
        center.removePendingNotificationRequests(withIdentifiers: [kind.rawValue])
        center.removeDeliveredNotifications(withIdentifiers: [kind.rawValue])
    }

    /// The app is open: what lies on the lock screen has done its work.
    func withdrawShown() {
        center.removeDeliveredNotifications(withIdentifiers: Kind.allCases.map(\.rawValue))
    }

    private func add(_ kind: Kind, _ trigger: UNNotificationTrigger) {
        // The same identifier: it takes the place of the one before.
        center.add(UNNotificationRequest(identifier: kind.rawValue, content: Self.content(kind), trigger: trigger))
    }

    private static func content(_ kind: Kind) -> UNNotificationContent {
        let c = UNMutableNotificationContent()
        switch kind {
        case .stopped:
            c.title = String(localized: "Your translation has stopped")
            c.body = String(localized: "Open the app and it goes on.")
            // The app itself advises Do Not Disturb. No sound: people are listening.
            c.interruptionLevel = .timeSensitive
        case .paused:
            c.title = String(localized: "Your translation is still paused")
            c.body = String(localized: "Open the app and tap “Go on” when the khutbah continues.")
            c.interruptionLevel = .timeSensitive
        case .friday:
            c.title = String(localized: "Jumu'a mubarak")
            c.body = String(localized: "Open Khutbah is ready. Tap “Translate” when the imam begins.")
            c.sound = .default
        }
        return c
    }

    #if DEBUG
    /// For the tests: the real notification, a few seconds from now.
    func show(_ kind: Kind) {
        // A name of its own: planning the real one would take this one's place.
        center.add(UNNotificationRequest(identifier: "test-\(kind.rawValue)", content: Self.content(kind),
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))
    }
    #endif
}

/// Before Apple's question, once after the first start. One button only, and it
/// leads to that question: Apple wants no other way out here.
struct NoticesCard: View {
    let next: () -> Void

    var body: some View {
        RugCard(title: "We only write when it matters",
                text: "When your translation stops, and on Fridays before the prayer.") {
            PrayerRug(bell: true)
        } answers: {
            Button(action: next) { Text("Continue").lineLimit(1).minimumScaleFactor(0.6) }
                .buttonStyle(MainButton())
        }
    }
}
