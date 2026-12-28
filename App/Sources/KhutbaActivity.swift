import ActivityKit
import Foundation

/// What the card on the lock screen shows. The app writes it, the extension in
/// App/LockScreen draws it. The texts come from the app, in the app's language.
struct KhutbaActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var detail: String
        /// Green dot and running time; otherwise the translation stands still.
        var running: Bool
    }

    let started: Date
    /// Shown once the app has not been heard from for a while: iOS may have closed it.
    let unsureTitle: String
    let unsureDetail: String
    let rightToLeft: Bool
}
