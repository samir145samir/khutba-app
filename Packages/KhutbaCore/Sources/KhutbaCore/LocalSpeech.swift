import Foundation

/// Can the text the phone wrote be trusted? On an echoing or far away voice
/// the recogniser invents sentences, and nobody could tell them from the imam's.
public enum SpeechTrust {

    public enum Verdict: Equatable, Sendable { case good, poor }

    // Measured with sermons in simulated halls and with noise (Dec 2026): real
    // pieces are above -0.16, invented text on noise was below -0.43.
    /// Mean log-probability of the tokens below which the text is a guess.
    public static let minSure: Float = -0.30
    /// Nobody speaks faster than this; more is invented. A calm sermon has 5 to
    /// 7, a fast imam 9 to 12: with a limit of 8 his words were thrown away for
    /// minutes although nearly all were right (Dec 2026, 7 to 10 % wrong).
    public static let maxTokensPerSecond = 16.0
    /// From here on it is fast speech. With echo its words run into each other
    /// and are wrong sooner, so the recogniser has to be surer.
    public static let fastTokensPerSecond = 8.0
    public static let minSureFast: Float = -0.20
    /// The same words more often than this in a row: the recogniser is stuck.
    /// (speech.c stops long loops itself and then reports a `sure` of -99.)
    public static let maxRepeats = 5
    /// Said many times on purpose: "Allahu akbar" (nine times at Eid) and
    /// "la ilaha illa Allah". Spelled as ArabicNormalizer writes them.
    static let dhikr: Set<String> = ["الله", "اكبر", "لا", "اله", "الا"]

    /// `sure`: mean log-probability (0 = certain); `seconds`: length of the sound.
    public static func judge(text: String, sure: Float, tokens: Int, seconds: Double) -> Verdict {
        let words = text.split(whereSeparator: \.isWhitespace)
        // Nothing heard is an answer too: a pause, a cough, the prayer.
        guard tokens > 0, !words.isEmpty else { return .good }
        if !(sure >= minSure) { return .poor }   // also when it is no number
        let pace = Double(tokens) / max(seconds, 1)
        if pace > maxTokensPerSecond || (pace > fastTokensPerSecond && sure < minSureFast) { return .poor }
        return repeats(ArabicNormalizer.words(text)) > maxRepeats ? .poor : .good
    }

    /// How often the same one to eight words follow each other at most.
    static func repeats(_ words: [String]) -> Int {
        var most = 1
        for length in 1...8 where words.count >= length * 2 {
            var same = 0
            for i in length..<words.count {
                same = words[i] == words[i - length] ? same + 1 : 0
                if same > 0, words[(i - length)...i].allSatisfy(dhikr.contains) { continue }
                most = max(most, same / length + 1)
            }
        }
        return most
    }
}

/// Is the sound so unclear that the text may be wrong? One piece does not show
/// it, the last five do. Measured in simulated rooms (Dec 2026): in every dome
/// and in loud murmur (about a third of the words wrong) the warning comes after
/// five to nine pieces, in 15 smaller rooms and the first real khutbah never.
public struct SoundWatch: Sendable {
    public static let unclearBelow: Float = -0.09
    public static let clearAbove: Float = -0.07
    static let window = 5, back = 3

    public private(set) var unclear = false
    private var last: [Float] = []

    public init() {}

    /// `sure`: how certain the recogniser was; `words`: how many it wrote.
    public mutating func heard(sure: Float, words: Int, poor: Bool) {
        // A pause or a single word says nothing about the sound.
        guard poor || words >= 3 else { return }
        last.append(poor || !sure.isFinite ? min(sure.isFinite ? sure : -1, SpeechTrust.minSure) : sure)
        if last.count > Self.window { last.removeFirst() }
        func middle(_ n: Int) -> Float { let s = last.suffix(n).sorted(); return s[s.count / 2] }
        if unclear { unclear = middle(Self.back) <= Self.clearAbove }
        else { unclear = last.count >= Self.window && middle(Self.window) < Self.unclearBelow }
    }
}

/// Who writes the text right now: the phone, or the server because the phone
/// cannot keep up. Times are seconds of any steady clock.
public struct LocalSpeechPolicy: Sendable {

    public enum Way: Equatable, Sendable {
        case phone
        /// The sound goes to the server.
        case server
        /// Too hot, and no sound may be sent: the pieces wait.
        case wait
    }

    public enum Trouble: Equatable, Sendable { case heat, slow, error }

    // Guesses, to be checked on a real phone in a real khutbah.
    /// A piece of sound may wait this long for its text.
    public static let maxBehind: TimeInterval = 20
    /// Without the server, "slow" is only over when the phone has clearly caught up.
    public static let caughtUp: TimeInterval = 8
    /// This long without trouble before the phone tries again.
    public static let calm: TimeInterval = 120
    /// With this switch to the server the phone stops trying.
    public static let maxSwitches = 2
    /// Without the server, pieces older than this are given up: a text that is
    /// minutes late helps nobody.
    public static let dropAfter: TimeInterval = 60
    /// After Stop the phone may write this long; then the rest goes as sound.
    public static let afterStop: TimeInterval = 4

    public let maySendSound: Bool
    /// Why the phone does not write as it should. nil: all is well.
    public private(set) var trouble: Trouble?
    private var switches = 0
    private var calmSince: TimeInterval?
    /// The server writes until the end of this recording.
    private var forGood = false

    public init(maySendSound: Bool) { self.maySendSound = maySendSound }

    public var way: Way {
        guard let trouble else { return .phone }
        if maySendSound { return .server }
        return trouble == .heat ? .wait : .phone
    }

    /// `behind`: how long the oldest piece without a text has been waiting.
    public mutating func update(hot: Bool, lowPower: Bool, behind: TimeInterval, now: TimeInterval) {
        guard maySendSound else {
            if hot { trouble = .heat; return }
            if trouble == .error { return }   // until a piece succeeds
            let limit = trouble == .slow ? Self.caughtUp : Self.maxBehind
            trouble = behind > limit ? .slow : nil
            return
        }
        if forGood { return }
        let bad: Trouble? = hot || lowPower ? .heat : behind > Self.maxBehind ? .slow : nil
        if trouble == nil {
            guard let bad else { return }
            trouble = bad
            calmSince = nil
            switches += 1
            forGood = switches >= Self.maxSwitches
        } else if bad != nil {
            calmSince = nil
        } else if let since = calmSince {
            if now - since >= Self.calm { trouble = nil; calmSince = nil }
        } else {
            calmSince = now
        }
    }

    /// The recogniser failed.
    public mutating func engineFailed() {
        trouble = .error
        forGood = maySendSound
    }

    /// A piece was written after all.
    public mutating func engineWorked() {
        if !maySendSound && trouble == .error { trouble = nil }
    }
}

/// What the person has agreed to send. A yes covers only what the text said,
/// so a way that sends more is asked for again.
public enum SendConsent {
    public static let none = 0
    /// Only the text leaves the phone.
    public static let textOnly = 1
    /// The sound too, but only when the phone cannot keep up
    /// or did not understand a piece.
    public static let soundIfNeeded = 2
    /// All the sound, as in the app without speech recognition on the phone.
    public static let allSound = 3

    public static func needed(phoneWrites: Bool, maySendSound: Bool) -> Int {
        guard phoneWrites else { return allSound }
        return maySendSound ? soundIfNeeded : textOnly
    }

    public static func mustAsk(given: Int, needed: Int) -> Bool { given < needed }

    /// Agreeing to less later never takes back an earlier yes.
    public static func after(given: Int, agreedTo level: Int) -> Int { max(given, level) }

    /// Whoever agreed in an earlier version agreed to all the sound.
    public static func migrated(given: Int, oldYes: Bool) -> Int { given == none && oldYes ? allSound : given }
}
