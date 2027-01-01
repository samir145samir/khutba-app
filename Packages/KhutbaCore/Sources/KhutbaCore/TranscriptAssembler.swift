import Foundation

// MARK: - Wire format shared with the backend

public struct ContextPair: Codable, Hashable, Sendable {
    public let arabic: String
    public let english: String
    public init(arabic: String, english: String) { self.arabic = arabic; self.english = english }
}

public struct TranslateRequest: Codable, Sendable {
    public let pending: String
    public let context: [ContextPair]
    public let target: String
    /// When true the backend translates everything, even an unfinished sentence.
    public let flush: Bool
    public init(pending: String, context: [ContextPair], target: String, flush: Bool) {
        self.pending = pending; self.context = context; self.target = target; self.flush = flush
    }
}

public struct TranslatedSegment: Codable, Hashable, Sendable {
    public let arabic: String
    public let english: String
    public let isQuran: Bool
    /// "94:1-8": looked up by the phone that records, nothing to search for.
    public let verse: String?
    public init(arabic: String, english: String, isQuran: Bool, verse: String? = nil) {
        self.arabic = arabic; self.english = english; self.isQuran = isQuran; self.verse = verse
    }
}

public struct TranslateResponse: Codable, Sendable {
    public let segments: [TranslatedSegment]
    public let remainder: String
    public init(segments: [TranslatedSegment], remainder: String) {
        self.segments = segments; self.remainder = remainder
    }
}

// MARK: - What the screen shows

public enum TranscriptItem: Identifiable, Hashable, Sendable {
    case speech(id: UUID, arabic: String, english: String)
    case quran(id: UUID, verses: [QuranVerse])
    /// Quran recitation that could not be found in the local database.
    case unverifiedQuran(id: UUID, arabic: String, english: String)
    /// A known hadith, always the whole text. said: the characters to mark.
    case hadith(id: UUID, Hadith, arabic: String, said: [Range<Int>])

    public var id: UUID {
        switch self {
        case .speech(let id, _, _), .quran(let id, _), .unverifiedQuran(let id, _, _), .hadith(let id, _, _, _): return id
        }
    }
}

/// Collects transcribed text until it forms complete sentences, then turns the
/// backend's sentence translations into screen items, swapping in the verified
/// Quran translation wherever a verse is recognized.
public final class TranscriptAssembler {

    public private(set) var items: [TranscriptItem] = []
    /// Everything received from the server, in order (saved as the manuscript).
    public private(set) var segments: [TranslatedSegment] = []
    public private(set) var pending: String = ""
    /// Where each block begins in `items`. A block is what came from the server
    /// in one go; the screen keeps it together, so readers find their place.
    public private(set) var blocks: [Int] = []
    /// The same places counted in `segments`, to find them again after a reconnect.
    private var blockSegments: [Int] = []
    private var pendingSince: Date?
    private let quran: QuranIndex
    private let target: String

    /// Unfinished text older than this is translated anyway.
    public var maxPendingAge: TimeInterval = 30
    public var maxPendingCharacters = 600

    public init(quran: QuranIndex, target: String = "en") {
        self.quran = quran
        self.target = target
    }

    /// Adds newly transcribed Arabic. Returns the request to send, or nil when
    /// there is nothing to translate.
    public func add(transcript: String, now: Date = Date()) -> TranslateRequest? {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            pending = pending.isEmpty ? text : pending + " " + text
            if pendingSince == nil { pendingSince = now }
        }
        return makeRequest(now: now, forceFlush: false)
    }

    /// Request that translates everything left (used when recording stops).
    public func flushRequest() -> TranslateRequest? {
        makeRequest(now: Date(), forceFlush: true)
    }

    private func makeRequest(now: Date, forceFlush: Bool) -> TranslateRequest? {
        guard !pending.isEmpty else { return nil }
        let tooOld = pendingSince.map { now.timeIntervalSince($0) > maxPendingAge } ?? false
        let tooLong = pending.count > maxPendingCharacters
        return TranslateRequest(pending: pending, context: recentContext(),
                                target: target, flush: forceFlush || tooOld || tooLong)
    }

    /// Applies a backend response for the `request` that was sent. Text that
    /// arrived while the request was running is kept.
    @discardableResult
    public func apply(_ response: TranslateResponse, for request: TranslateRequest,
                      now: Date = Date()) -> [TranscriptItem] {
        var newItems: [TranscriptItem] = []
        for seg in response.segments {
            newItems.append(contentsOf: items(for: seg))
        }
        items.append(contentsOf: newItems)

        // Text appended after the request was built stays pending.
        let arrivedLater: String
        if pending.hasPrefix(request.pending) {
            arrivedLater = String(pending.dropFirst(request.pending.count))
                .trimmingCharacters(in: .whitespaces)
        } else {
            arrivedLater = ""
        }
        let remainder = request.flush ? "" : response.remainder
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pending = [remainder, arrivedLater].filter { !$0.isEmpty }.joined(separator: " ")
        pendingSince = pending.isEmpty ? nil : (remainder.isEmpty ? now : pendingSince)
        return newItems
    }

    /// The last words said, and where in the Quran the last verse shown ended,
    /// to notice "Allah says" and to follow a recitation in order.
    private var before = ""
    private var lastEnd: QuranIndex.End?

    func items(for seg: TranslatedSegment) -> [TranscriptItem] {
        if let known = seg.verse.map(quran.verses(in:)), let last = known.last {
            before = ArabicNormalizer.split(last.arabic).suffix(12).joined(separator: " ")
            lastEnd = quran.end(of: last)
            var new = known
            if case .quran(_, let shown)? = items.last { new.removeAll { v in shown.contains { $0.number == v.number } } }
            return new.isEmpty ? [] : [.quran(id: UUID(), verses: new)]
        }
        var (verses, share, end) = quran.find(seg.arabic, before: before, last: lastEnd, flagged: seg.isQuran)
        before = ArabicNormalizer.split(before + " " + seg.arabic).suffix(12).joined(separator: " ")
        lastEnd = end
        let segWords = max(ArabicNormalizer.words(seg.arabic).count, 1)
        if !verses.isEmpty {
            // The imam often recites one verse in pieces: show each verse once.
            if case .quran(_, let shown)? = items.last {
                verses.removeAll { v in shown.contains { $0.number == v.number } }
            }
            // The verse replaces the sentence only if it is (nearly) all that
            // was said; otherwise the sentence stays and the verse follows.
            let all = share >= (seg.isQuran ? 0.5 : QuranIndex.mostly)
            let sentence = TranscriptItem.speech(id: UUID(), arabic: seg.arabic, english: seg.english)
            if verses.isEmpty { return all && seg.isQuran ? [] : [sentence] }
            let quote = TranscriptItem.quran(id: UUID(), verses: verses)
            return all ? [quote] : [sentence, quote]
        }
        // Long passages flagged as Quran but not found are usually speech.
        if seg.isQuran && segWords <= 25 {
            return [.unverifiedQuran(id: UUID(), arabic: seg.arabic, english: seg.english)]
        }
        return [.speech(id: UUID(), arabic: seg.arabic, english: seg.english)]
    }

    private func recentContext() -> [ContextPair] {
        var pairs: [ContextPair] = []
        for item in items.reversed() {
            switch item {
            case .speech(_, let ar, let en), .unverifiedQuran(_, let ar, let en):
                pairs.append(ContextPair(arabic: ar, english: en))
            case .quran(_, let vs):
                for v in vs.reversed() { pairs.append(ContextPair(arabic: v.arabic, english: v.english)) }
            case .hadith(_, let h, let ar, _): pairs.append(ContextPair(arabic: ar, english: h.german))
            }
            if pairs.count >= 3 { break }
        }
        return Array(pairs.prefix(3).reversed())
    }

    // MARK: Live text from the server (translation already done there)

    /// Appends segments translated by the server; returns the new screen items.
    @discardableResult
    public func ingest(_ segments: [TranslatedSegment]) -> [TranscriptItem] {
        let begin = items.count, first = self.segments.count
        self.segments.append(contentsOf: segments)
        var new: [TranscriptItem] = []
        for seg in segments {
            let made = items(for: seg)
            items.append(contentsOf: made)   // appended one by one so split verses are merged
            new.append(contentsOf: made)
        }
        if !new.isEmpty { blocks.append(begin); blockSegments.append(first) }
        return new
    }

    /// Replaces everything with the server's full history (on (re)connect, and
    /// in a new language). What was on the screen keeps its blocks, what came
    /// meanwhile is one new block.
    public func replaceAll(with segments: [TranslatedSegment], pending: String) {
        let old = self.segments
        let goesOn = !old.isEmpty && segments.count >= old.count && zip(old, segments).allSatisfy { $0.arabic == $1.arabic }
        let begins = Set(goesOn ? blockSegments + [old.count] : [0])
        before = ""
        lastEnd = nil
        items = []
        blocks = []
        blockSegments = []
        self.segments = segments
        var waiting: Int?
        for (i, seg) in segments.enumerated() {
            if begins.contains(i) { waiting = i }
            let made = items(for: seg)
            if let first = waiting, !made.isEmpty {
                blocks.append(items.count)
                blockSegments.append(first)
                waiting = nil
            }
            items.append(contentsOf: made)
        }
        self.pending = pending
    }

    public func setPending(_ text: String) {
        pending = text
    }

    public func reset() {
        before = ""
        lastEnd = nil
        items = []
        blocks = []
        blockSegments = []
        segments = []
        pending = ""
        pendingSince = nil
    }

    /// Plain-text export of the whole session.
    public func exportText() -> String {
        items.map { item -> String in
            switch item {
            case .speech(_, let ar, let en): return "\(en)\n\(ar)"
            case .unverifiedQuran(_, let ar, let en): return "[Quran] \(en)\n\(ar)"
            case .hadith(_, let h, let ar, _): return "[\(h.source), HadeethEnc.com] \(h.german)\n\(ar)"
            case .quran(_, let vs):
                return vs.map { "[\($0.reference)] \($0.english)\n\($0.arabic)" }.joined(separator: "\n")
            }
        }.joined(separator: "\n\n")
    }
}
