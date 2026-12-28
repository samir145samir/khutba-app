import Foundation

/// The grey line under the translation: the imam's words before they are
/// translated. In the order in which they were spoken: what the server holds
/// back (an unfinished sentence), pieces on their way to it, and what this
/// phone has understood so far of the piece it is still listening to.
public struct EarlyText: Equatable, Sendable {
    /// Seconds of a piece after which the phone listens to it early. Each time
    /// it hears the piece from its beginning, so more often would cost too much.
    public static let steps: [Double] = [4, 8, 14]

    private var held = ""
    private var written: [String] = []
    /// The first of `written` is at the server now.
    private var sending = false
    private var early = ""

    public init() {}

    public var line: String {
        ([held] + written + [early]).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// So far of the piece that is not finished yet.
    public mutating func heard(_ text: String) { early = text }

    /// The piece is finished (empty: not understood); it now waits to be sent.
    public mutating func wrote(_ text: String) { early = ""; written.append(text) }

    public mutating func sends() { sending = !written.isEmpty }

    /// The server has the piece (or never will): from here on its own words count.
    public mutating func answered() {
        guard sending else { return }
        sending = false
        written.removeFirst()
    }

    public mutating func server(holds text: String) { held = text }

    /// The phone stopped listening: only the server's words are left.
    public mutating func stopped() { written = []; sending = false; early = "" }

    /// Is it time to listen early? `last`: the length at the last time.
    public static func due(seconds: Double, last: Double) -> Bool {
        steps.contains { last < $0 && seconds >= $0 }
    }
}
