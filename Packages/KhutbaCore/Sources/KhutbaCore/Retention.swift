import Foundation

/// "Does this phone come back?" worked out on the phone itself: only the
/// category is ever sent, so the server never links one visit to another.
public enum Retention {
    /// new, same_week, last_week, 2_4_weeks or lapsed (calendar weeks, ISO).
    public static func category(lastActive: Date?, now: Date, timeZone: TimeZone = .current) -> String {
        guard let last = lastActive else { return "new" }
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        guard let a = cal.dateInterval(of: .weekOfYear, for: last)?.start,
              let b = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return "lapsed" }
        let weeks = cal.dateComponents([.weekOfYear], from: a, to: b).weekOfYear ?? 99
        switch weeks {
        case ..<1: return "same_week"
        case 1: return "last_week"
        case 2...4: return "2_4_weeks"
        default: return "lapsed"
        }
    }
}
