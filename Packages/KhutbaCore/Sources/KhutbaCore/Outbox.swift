import Foundation

/// A piece of the khutbah in the words of the imam, as the phone wrote it.
public struct WrittenPiece: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let text: String
    /// Recited after this text ("16:90").
    public let verses: [String]
    public let seconds: Double
    /// When its last word was spoken.
    public let at: Date

    public init(id: String, text: String, verses: [String] = [], seconds: Double, at: Date) {
        self.id = id; self.text = text; self.verses = verses; self.seconds = seconds; self.at = at
    }
}

/// What the phone has written in one recording and has no translation for yet.
/// It is a file (Late.swift), so nothing is lost without internet, after Stop
/// or when iOS closes the app.
public struct Outbox: Codable, Equatable, Sendable {
    public let started: Date
    /// The language of the khutbah, and the one it is read in.
    public let source: String
    public let language: String
    /// The entry in the archive. nil: the server has not said yet which khutbah this is.
    public var archive: String?
    public var session: String?
    public var khutbah: String?
    public var place: String?
    public var city: String?
    public private(set) var pieces: [WrittenPiece] = []
    /// At the server, but the translation has not come back.
    public private(set) var sent: Set<String> = []

    public init(started: Date, source: String, language: String) {
        self.started = started; self.source = source; self.language = language
    }

    public var awaitsAnswer: Bool { !sent.isEmpty }

    public mutating func add(_ piece: WrittenPiece) { pieces.append(piece) }

    /// The server has it.
    public mutating func sent(_ id: String) { if pieces.contains(where: { $0.id == id }) { sent.insert(id) } }

    /// Nobody will ever translate it.
    public mutating func drop(_ id: String) { pieces.removeAll { $0.id == id }; sent.remove(id) }

    /// Everything the server has is translated and here, except the words it
    /// still holds back (an unfinished sentence, always the last ones).
    public mutating func translated(except waiting: String) {
        var words = Self.count(waiting), keep = Set<String>()
        for piece in pieces.reversed() where sent.contains(piece.id) {
            guard words > 0 else { break }
            keep.insert(piece.id)
            words -= Self.count(piece.text)
        }
        pieces.removeAll { sent.contains($0.id) && !keep.contains($0.id) }
        sent = keep
    }

    /// Another phone wrote the same khutbah.
    public mutating func clear() { pieces = []; sent = [] }

    private static func count(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }
}

/// How a khutbah that was written without internet is handed in: a few pieces
/// at a time, the unfinished sentence again in front of the next ones.
public enum LateBatch {
    public static let pieces = 3

    /// How many of the waiting pieces go out now.
    public static func count(_ waiting: [WrittenPiece]) -> Int { min(pieces, waiting.count) }

    /// What still waits after the answer. `rest`: not translated yet.
    public static func after(_ waiting: [WrittenPiece], taken: Int, rest: String) -> [WrittenPiece] {
        let left = Array(waiting.dropFirst(taken))
        guard !rest.isEmpty, taken > 0, taken <= waiting.count else { return left }
        let last = waiting[taken - 1]
        return [WrittenPiece(id: last.id, text: rest, seconds: 0, at: last.at)] + left
    }
}
