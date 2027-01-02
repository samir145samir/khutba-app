import Foundation

/// How sure a recogniser must be. Each one counts differently: the numbers of
/// one say nothing about the other.
public struct SpeechLimits: Equatable, Sendable {
    /// Mean log-probability of the tokens below which the text is a guess.
    public let minSure: Float
    /// Nobody speaks faster than this; more is invented.
    public let maxTokensPerSecond: Double
    /// From here on it is fast speech. With echo its words run into each other
    /// and are wrong sooner, so the recogniser has to be surer.
    public let fastTokensPerSecond: Double
    public let minSureFast: Float
    /// SoundWatch: many mistakes from here on, and clear again above that.
    public let unclearBelow: Float
    public let clearAbove: Float
    /// SoundWatch: hardly a sentence is right any more. nil: only poor pieces stop the text.
    public let hopelessBelow: Float?
    public let hopefulAbove: Float
    /// Three bad pieces are enough at the beginning; otherwise five must be
    /// there first. (After that it is the same: three of the last five.)
    let warnsEarly: Bool
    /// Said many times on purpose, spelled as `SpeechTrust.words` writes them.
    let dhikr: Set<String>
    let latin: Bool

    /// Cohere Transcribe 2.0 Nano. Measured with sermons in simulated halls and
    /// with noise (Dec 2026): real pieces are above -0.16, invented text on
    /// noise was below -0.43. A calm sermon has 5 to 7 tokens a second, a fast
    /// imam 9 to 12: with a limit of 8 his words were thrown away for minutes
    /// although nearly all were right (7 to 10 % wrong).
    public static let arabic = SpeechLimits(
        minSure: -0.30, maxTokensPerSecond: 16, fastTokensPerSecond: 8, minSureFast: -0.20,
        unclearBelow: -0.09, clearAbove: -0.07, hopelessBelow: nil, hopefulAbove: 0, warnsEarly: false,
        dhikr: ["الله", "اكبر", "لا", "اله", "الا"], latin: false)

    /// TinyASR. Measured with 10 sermons in 12 simulated rooms (31 Dec 2026,
    /// 2458 pieces): pieces below -0.60 are mostly wrong. Below -0.22 fewer than
    /// 93 of 100 statements of the translation are right; every sermon with more
    /// than a fifth of the words wrong was warned about. Below -0.42 are domes and
    /// loud murmur. At most 6 tokens a second.
    public static let turkish = SpeechLimits(
        minSure: -0.60, maxTokensPerSecond: 14, fastTokensPerSecond: 8, minSureFast: -0.42,
        unclearBelow: -0.22, clearAbove: -0.176, hopelessBelow: -0.42, hopefulAbove: -0.336, warnsEarly: true,
        dhikr: ["allahu", "ekber", "la", "ilahe", "illallah", "amin"], latin: true)
}

/// Can the text the phone wrote be trusted? On an echoing or far away voice
/// the recogniser invents sentences, and nobody could tell them from the imam's.
public enum SpeechTrust {

    public enum Verdict: Equatable, Sendable { case good, poor }

    /// The same words more often than this in a row: the recogniser is stuck.
    /// (speech.c stops long loops itself and then reports a `sure` of -99.)
    public static let maxRepeats = 5

    /// `sure`: mean log-probability (0 = certain); `seconds`: length of the sound.
    public static func judge(text: String, sure: Float, tokens: Int, seconds: Double, limits: SpeechLimits = .arabic) -> Verdict {
        let words = text.split(whereSeparator: \.isWhitespace)
        // Nothing heard is an answer too: a pause, a cough, the prayer.
        guard tokens > 0, !words.isEmpty else { return .good }
        if !(sure >= limits.minSure) { return .poor }   // also when it is no number
        let pace = Double(tokens) / max(seconds, 1)
        if pace > limits.maxTokensPerSecond || (pace > limits.fastTokensPerSecond && sure < limits.minSureFast) { return .poor }
        // Said many times on purpose: "Allahu akbar" (nine times at Eid) and "la ilaha illa Allah".
        return repeats(self.words(text, limits), but: limits.dhikr) > maxRepeats ? .poor : .good
    }

    /// The words without anything that is written now one way, now another.
    static func words(_ text: String, _ limits: SpeechLimits) -> [String] {
        guard limits.latin else { return ArabicNormalizer.words(text) }
        return text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "tr"))
            .split { !$0.isLetter }.map(String.init)
    }

    /// How often the same one to eight words follow each other at most.
    static func repeats(_ words: [String], but dhikr: Set<String> = SpeechLimits.arabic.dhikr) -> Int {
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
/// (That is Arabic; for Turkish see SpeechLimits.)
public struct SoundWatch: Sendable {
    static let window = 5, back = 3

    public private(set) var unclear = false
    /// Hardly anything is understood: better no text than this one.
    public private(set) var hopeless = false
    private let limits: SpeechLimits
    private var last: [Float] = []

    public init(_ limits: SpeechLimits = .arabic) { self.limits = limits }

    /// `sure`: how certain the recogniser was; `words`: how many it wrote.
    public mutating func heard(sure: Float, words: Int, poor: Bool) {
        // A pause or a single word says nothing about the sound.
        guard poor || words >= 3 else { return }
        last.append(poor || !sure.isFinite ? min(sure.isFinite ? sure : -1, limits.minSure) : sure)
        if last.count > Self.window { last.removeFirst() }
        func middle(_ n: Int) -> Float { let s = last.suffix(n).sorted(); return s[s.count / 2] }
        let enough = limits.warnsEarly || last.count >= Self.window
        func mostly(below limit: Float) -> Bool { enough && last.filter { $0 < limit }.count > Self.window / 2 }
        if unclear { unclear = middle(Self.back) <= limits.clearAbove }
        else { unclear = mostly(below: limits.unclearBelow) }
        guard let end = limits.hopelessBelow else { return }
        hopeless = hopeless ? middle(Self.back) <= limits.hopefulAbove : mostly(below: end)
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
    /// Without internet it is translated afterwards anyway.
    public static let dropAfterOffline: TimeInterval = 10 * 60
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
