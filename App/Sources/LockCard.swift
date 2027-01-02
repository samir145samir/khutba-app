import ActivityKit
import Foundation

/// The card on the lock screen of the phone that translates (a Live Activity).
/// It holds no text of the khutbah. iOS counts the time by itself; only when
/// something changes does the app have to write to the card.
@MainActor
final class LockCard {
    static let shared = LockCard()

    /// Without news for so long, the card no longer claims that it is running.
    private static let trust: TimeInterval = 180
    /// iOS counts how often a card changes, so an unchanged one is renewed rarely.
    private static let renewal: TimeInterval = 60

    private var card: Activity<KhutbaActivity>?
    private var shown: KhutbaActivity.ContentState?
    private var renewed = Date.distantPast
    private var last: Task<Void, Never>?
    /// The phone writes the khutbah itself, also without internet.
    var writes = false
    /// Too hot, or the sound is too poor: no text comes, as the app says too.
    var stalled = false
    /// By the person, in the app.
    var paused = false
    /// The prayer begins (LiveSession.endsAt).
    var endsAt: Date? { didSet { if endsAt != nil { asking = false } } }
    /// The buttons lead here.
    var act: ((CardAct) -> Void)?
    var mayPause: () -> Bool = { false }
    /// "End the khutbah?" stands on the card. Without an answer it goes away again.
    private var asking = false
    private var askedAt = Date.distantPast
    private static let patience: TimeInterval = 15
    private var problem: LiveSession.Problem?

    /// A card from before belongs to an app that iOS has closed.
    private init() {
        for old in Activity<KhutbaActivity>.activities { Task { await old.end(nil, dismissalPolicy: .immediate) } }
        CardTap.tapped = { [weak self] in self?.tapped($0) }
    }

    private func tapped(_ button: CardAct) {
        guard card != nil else { return }
        asking = button == .ask
        if asking {
            askedAt = Date()
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.patience * 1_000_000_000))
                guard let self, self.asking, Date().timeIntervalSince(self.askedAt) >= Self.patience - 1 else { return }
                self.asking = false
                self.update(self.problem)
            }
        } else {
            act?(button)
        }
        update(problem)
    }

    /// The card with its buttons.
    private func state(for problem: LiveSession.Problem?) -> KhutbaActivity.ContentState {
        var s = words(for: problem)
        if let endsAt {
            s.title = String(localized: "The prayer begins")
            s.detail = String(localized: "The khutbah ends by itself")
            s.until = endsAt
            s.left = CardButton(label: String(localized: "No, go on"), act: .stay, look: .quiet)
            s.right = CardButton(label: String(localized: "End now"), act: .end, look: .end)
        } else if asking {
            // "No" comes where "End khutbah" was: a second tap on the same place ends nothing.
            s.title = String(localized: "End the khutbah?")
            s.left = CardButton(label: String(localized: "Yes, end it"), act: .end, look: .end)
            s.right = CardButton(label: String(localized: "No, go on"), act: .stay, look: .quiet)
        } else {
            if paused { s.left = CardButton(label: String(localized: "Go on"), symbol: "play.fill", act: .goOn, look: .go) }
            else if mayPause() { s.left = CardButton(label: String(localized: "Pause"), symbol: "pause.fill", act: .pause, look: .quiet) }
            s.right = CardButton(label: String(localized: "End khutbah"), act: .ask, look: .ask)
        }
        return s
    }

    private func words(for problem: LiveSession.Problem?) -> KhutbaActivity.ContentState {
        let khutbah = String(localized: "Khutbah")
        if paused { return .init(title: String(localized: "Paused"), detail: khutbah, running: false) }
        switch problem {
        case .call, .micFailed:
            return .init(title: String(localized: "Your translation has stopped"),
                         detail: String(localized: "Open the app and it goes on."), running: false)
        case .limit, .removed:
            return .init(title: String(localized: "Your translation has stopped"), detail: khutbah, running: false)
        case .offline where writes:
            return .init(title: String(localized: "No internet"), detail: String(localized: "Your phone keeps writing."), running: true)
        case .offline, .server, .noServer:
            return .init(title: String(localized: "Paused"), detail: khutbah, running: false)
        case .noPosition, .imprecise, nil:
            if stalled { return .init(title: String(localized: "Paused"), detail: khutbah, running: false) }
            return .init(title: String(localized: "Translation is running"), detail: khutbah, running: true)
        }
    }

    /// Only possible while the app is open, which it is when somebody taps "Translate".
    func begin(started: Date, problem: LiveSession.Problem?) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        asking = false
        self.problem = problem
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let about = KhutbaActivity(started: started, unsureTitle: String(localized: "Khutbah"),
                                   unsureDetail: String(localized: "Open the app to see whether it is still running."),
                                   rightToLeft: Locale.Language(identifier: language).characterDirection == .rightToLeft)
        let state = state(for: problem)
        card = try? Activity.request(attributes: about, content: Self.content(state))
        shown = card == nil ? nil : state
        renewed = Date()
    }

    /// The phone still listens, or something has changed.
    func update(_ problem: LiveSession.Problem?) {
        self.problem = problem
        let state = state(for: problem)
        guard let card, state != shown || Date().timeIntervalSince(renewed) > Self.renewal else { return }
        shown = state
        renewed = Date()
        let content = Self.content(state)
        inOrder { await card.update(content) }
    }

    func end() {
        guard let card else { return }
        self.card = nil
        shown = nil
        inOrder { await card.end(nil, dismissalPolicy: .immediate) }
    }

    private static func content(_ state: KhutbaActivity.ContentState) -> ActivityContent<KhutbaActivity.ContentState> {
        // "Stopped" stays true without news.
        ActivityContent(state: state, staleDate: state.running ? Date().addingTimeInterval(trust) : nil)
    }

    /// Two changes right after each other must not overtake each other.
    private func inOrder(_ change: @escaping () async -> Void) {
        let before = last
        last = Task { await before?.value; await change() }
    }
}
