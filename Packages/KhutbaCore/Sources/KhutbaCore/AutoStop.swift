import Foundation

/// When a recording ends by itself. Nobody should carry a listening phone
/// home from the mosque, and nothing may end while the imam still speaks.
public enum AutoStop {

    public enum Reason: String, Equatable, Sendable { case silence, left, tooLong, prayer }

    /// Nobody has spoken for this long.
    public static let silence: TimeInterval = 10 * 60
    /// Before the first word: people tap early and the mosque is still quiet.
    public static let quietStart: TimeInterval = 45 * 60
    /// No khutbah with prayer takes longer.
    public static let longest: TimeInterval = 90 * 60
    /// This far from where the recording began is another place.
    public static let distance = 300.0

    /// `silentFor` only counts time in which text could have arrived (not
    /// while offline, during a call or when the server fails).
    public static func reason(recordedFor: TimeInterval, silentFor: TimeInterval, heardWords: Bool,
                              movedMeters: Double?, walkedAway: Bool) -> Reason? {
        if walkedAway { return .left }
        if let m = movedMeters, m > distance { return .left }
        if silentFor >= (heardWords ? silence : quietStart) { return .silence }
        if recordedFor >= longest { return .tooLong }
        return nil
    }
}

/// Notices that the phone is carried along for minutes, from the raw motion
/// (no permission needed). A phone on the carpet, in a hand while reading or
/// in a pocket during the prayer never moves like steps for that long.
public struct WalkDetector: Sendable {
    /// Strength of the movement in g that counts as walking.
    public static let steps: ClosedRange<Double> = 0.10...1.2
    /// Three minutes, nine out of ten seconds of them in steps.
    public static let window = 180
    public static let share = 0.9

    private var second: [Double] = []
    private var walked: [Bool] = []
    private let perSecond: Int

    public init(samplesPerSecond: Int = 10) { perSecond = samplesPerSecond }

    /// Feeds one measurement (length of the acceleration in g, 1 = at rest).
    /// True once the phone has been carried away.
    public mutating func add(_ g: Double) -> Bool {
        second.append(g)
        guard second.count >= perSecond else { return false }
        let mean = second.reduce(0, +) / Double(second.count)
        let rms = (second.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(second.count)).squareRoot()
        second.removeAll(keepingCapacity: true)
        walked.append(Self.steps.contains(rms))
        if walked.count > Self.window { walked.removeFirst() }
        guard walked.count == Self.window else { return false }
        return Double(walked.filter { $0 }.count) >= Double(Self.window) * Self.share
    }
}

/// The last sound a phone heard. A backup phone keeps 45 seconds; while the
/// recording phone is still looking for the server it keeps ten minutes.
public struct SoundBuffer: Sendable {
    public static let backupSeconds = 45.0
    public static let startSeconds = 600.0
    /// Sent on top of what is missing, so no word is cut in half.
    public static let marginSeconds = 3.0

    public private(set) var samples: [Float] = []
    public let rate: Double

    public init(rate: Double = 16_000) { self.rate = rate }

    public mutating func add(_ new: [Float], keep seconds: Double) {
        samples.append(contentsOf: new)
        let limit = Int(seconds * rate)
        // Trimmed in steps of 5 s: moving the memory each time costs battery.
        if samples.count > limit + Int(5 * rate) { samples.removeFirst(samples.count - limit) }
    }

    /// What the server is missing: everything since `gapSeconds` ago (plus
    /// the margin), or all of it when the server has heard nothing yet.
    public mutating func take(gapSeconds: Double?) -> [Float] {
        defer { samples = [] }
        guard let gap = gapSeconds else { return samples }
        let n = min(samples.count, Int((max(gap, 0) + Self.marginSeconds) * rate))
        return Array(samples.suffix(n))
    }

    public mutating func clear() { samples = [] }
}
