import Foundation

/// What to do with a chunk of audio that did not reach the server. Losing a
/// chunk means a hole in the khutbah, so it is sent again whenever that can
/// help. Every chunk keeps its id: the server never counts one twice.
public enum UploadPolicy {

    public enum Failure: Equatable, Sendable {
        /// No answer: offline, timeout, connection lost.
        case network
        /// The server answered with this status.
        case status(Int)
        /// Today's budget is used up: sending again cannot help.
        case limitReached
    }

    /// Without network, chunks wait this long for the connection to return.
    public static let maxOfflineSeconds: TimeInterval = 10 * 60
    /// A chunk the server keeps failing on must not block the ones after it
    /// for longer than this. Most failures of the AI are over sooner.
    public static let maxServerSeconds: TimeInterval = 90

    /// Seconds until the next try, or nil to give this chunk up.
    /// `attempt` is the number of tries so far, `age` the time since the first.
    public static func retryDelay(after failure: Failure, attempt: Int, age: TimeInterval) -> TimeInterval? {
        let delay = min(pow(2, Double(max(attempt, 1) - 1)), 10)
        switch failure {
        case .network:
            return age < maxOfflineSeconds ? delay : nil
        case .status(let code) where code == 429 || code >= 500:
            return age < maxServerSeconds ? delay : nil
        case .status, .limitReached:
            return nil
        }
    }
}
