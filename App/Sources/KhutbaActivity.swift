import ActivityKit
import AppIntents
import Foundation

/// What the card on the lock screen shows. The app writes it, the extension in
/// App/LockScreen draws it. The texts come from the app, in the app's language.
struct KhutbaActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var detail: String
        /// Red bead and running time; otherwise the translation stands still.
        var running: Bool
        /// The prayer begins: counts down to the end.
        var until: Date?
        var left: CardButton?
        var right: CardButton?
    }

    let started: Date
    /// Shown once the app has not been heard from for a while: iOS may have closed it.
    let unsureTitle: String
    let unsureDetail: String
    let rightToLeft: Bool
}

/// A button on the card.
struct CardButton: Codable, Hashable {
    /// `ask`: an edge only, it does not end anything yet. `end`: red, the answer that ends.
    enum Look: String, Codable { case quiet, go, ask, end }
    var label: String
    var symbol: String?
    var act: CardAct
    var look: Look
}

/// `ask`: first "End the khutbah?", so that no pocket ends it. `stay`: no to that, or to the countdown.
enum CardAct: String, Codable { case pause, goOn, ask, end, stay }

/// A tap on the card. iOS runs this in the app, without opening it.
struct CardTap: LiveActivityIntent {
    static var title: LocalizedStringResource = "Khutbah"
    static var isDiscoverable = false
    @Parameter(title: "Button") var act: String

    init() {}
    init(_ act: CardAct) { self.act = act.rawValue }

    /// Set by the app (LockCard); nothing in the extension.
    @MainActor static var tapped: ((CardAct) -> Void)?

    @MainActor func perform() async throws -> some IntentResult {
        if let act = CardAct(rawValue: act) { Self.tapped?(act) }
        return .result()
    }
}
