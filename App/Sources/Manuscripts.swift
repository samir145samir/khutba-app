import Foundation
import SwiftUI
import KhutbaCore
import UIKit

struct KhutbaSummary: Codable, Hashable {
    var title: String
    var summary: String
    var keyPoints: [String]
}

/// A saved khutbah: everything that was translated, plus an AI summary.
/// Stored on the phone as one JSON file per khutbah.
struct Manuscript: Codable, Identifiable, Hashable {
    let id: String              // live session and khutbah
    /// The live session and which khutbah in it (for the shared summary).
    var session: String?
    var khutbah: String?
    var date: Date
    var updated: Date
    /// The mosque (Apple Maps), else street and town.
    var place: String?
    /// The town of the mosque.
    var city: String?
    var segments: [TranslatedSegment]
    var summary: KhutbaSummary?
    /// Number of segments the summary was made from.
    var summarizedCount: Int?
    /// Language of the translation (and the summary).
    var lang: String?
    /// The reader's rating of the translation: 1 good, -1 bad.
    var rating: Int?
    /// The language of the khutbah, where something had to wait.
    var source: String?
    /// Written without internet and not translated yet.
    var waiting: [WrittenPiece]?
    /// Translated afterwards, and behind how many of the live sentences it stands.
    var late: [TranslatedSegment]?
    var lateAt: Int?

    var isWaiting: Bool { waiting?.isEmpty == false }

    var title: String {
        if let t = summary?.title, !t.isEmpty { return t }
        return String(localized: "Khutbah of \(date.formatted(date: .abbreviated, time: .omitted))")
    }

    /// "Masjid Al-Iman, Berlin". Some names already contain the town.
    var whereabouts: String? {
        guard let place, !place.isEmpty else { return city }
        guard let city, !city.isEmpty, !place.localizedCaseInsensitiveContains(city) else { return place }
        return "\(place), \(city)"
    }

    var summaryIsOutdated: Bool {
        guard summary != nil, let n = summarizedCount else { return true }
        return segments.count - n >= 5
    }

    /// Screen items with Quran verses recognised, like during the live khutbah.
    var items: [TranscriptItem] {
        let a = TranscriptAssembler(quran: .shared)
        a.replaceAll(with: segments, pending: "")
        return a.items
    }
}

@MainActor
final class ManuscriptStore: ObservableObject {

    static let shared = ManuscriptStore()

    @Published private(set) var all: [Manuscript] = []

    private let folder: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("manuscripts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private init() { load() }

    private func file(_ id: String) -> URL { folder.appendingPathComponent("\(id).json") }

    func load() {
        let dec = JSONDecoder()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        all = files.filter { $0.pathExtension == "json" }
            .compactMap { try? dec.decode(Manuscript.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date > $1.date }
    }

    func manuscript(_ id: String) -> Manuscript? { all.first { $0.id == id } }

    /// Saves the live text of a session (called as it grows).
    func record(id: String, session: String, khutbah: String?, place: String?, city: String?, segments: [TranslatedSegment]) {
        guard segments.count >= 2, !deleted.contains(id) else { return }
        let existing = manuscript(id)
        if existing == nil { Analytics.track(.manuscriptSaved) }
        var m = existing
            ?? Manuscript(id: id, session: session, khutbah: khutbah, date: Date(), updated: Date(), place: place, city: city, segments: [], summary: nil)
        // What was translated afterwards is only here, not in the live text.
        if let late = m.late, let at = m.lateAt {
            guard at <= segments.count else { return }
            m.segments = Array(segments.prefix(at)) + late + segments.dropFirst(at)
        } else {
            m.segments = segments
        }
        m.lang = Languages.currentTarget
        m.updated = Date()
        if m.place == nil { m.place = place; m.city = city }
        save(m)
    }

    /// A recording is over and not everything was translated: it waits in the
    /// archive. `live`: the sentences of this khutbah that are on the screen.
    /// Returns the entry, nil when nothing waits.
    func keepWaiting(_ box: Outbox, live: [TranslatedSegment]) -> String? {
        guard let first = box.pieces.first, let last = box.pieces.last else { return nil }
        let id = box.archive ?? "local-\(UUID().uuidString.lowercased())"
        guard !deleted.contains(id) else { return nil }
        let existing = manuscript(id)
        if existing == nil { Analytics.track(.manuscriptSaved) }
        var m = existing ?? Manuscript(id: id, session: box.archive == nil ? nil : box.session, khutbah: box.archive == nil ? nil : box.khutbah,
                                       date: min(box.started, first.at), updated: last.at, place: box.place, city: box.city,
                                       segments: box.archive == nil ? [] : live, summary: nil, lang: box.language)
        m.source = box.source
        m.waiting = (m.waiting ?? []) + box.pieces
        if m.late == nil { m.late = []; m.lateAt = m.segments.count }
        m.updated = max(m.updated, last.at)
        save(m)
        return id
    }

    /// The server has translated the first of the waiting pieces.
    func translated(_ id: String, first pieces: [String], segments: [TranslatedSegment], rest: String) {
        guard var m = manuscript(id), let waiting = m.waiting, waiting.prefix(pieces.count).map(\.id) == pieces else { return }
        // Behind what was translated before, in front of what was said live later.
        let end = min((m.lateAt ?? m.segments.count) + (m.late?.count ?? 0), m.segments.count)
        m.segments.insert(contentsOf: segments, at: end)
        m.late = (m.late ?? []) + segments
        m.waiting = LateBatch.after(waiting, taken: pieces.count, rest: rest)
        save(m)
        if !m.isWaiting { startSummary(id, wait: false) }
    }

    func save(_ m: Manuscript) {
        if let data = try? JSONEncoder().encode(m) {
            try? data.write(to: file(m.id), options: .atomic)
        }
        if let i = all.firstIndex(where: { $0.id == m.id }) { all[i] = m } else { all.insert(m, at: 0) }
        all.sort { $0.date > $1.date }
    }

    func rate(_ id: String, good: Bool) {
        guard var m = manuscript(id), m.rating == nil else { return }
        m.rating = good ? 1 : -1
        save(m)
        Analytics.track(good ? .feedbackUp : .feedbackDown)
    }

    /// The entry just deleted, for "Undo".
    @Published private(set) var lastDeleted: Manuscript?

    /// Deleted while the khutbah still goes on: it must not come back.
    private var deleted: Set<String> = []

    func undoDelete() {
        guard let m = lastDeleted else { return }
        lastDeleted = nil
        deleted.remove(m.id)
        save(m)
    }

    func delete(_ m: Manuscript) {
        lastDeleted = m
        deleted.insert(m.id)
        try? FileManager.default.removeItem(at: file(m.id))
        all.removeAll { $0.id == m.id }
        Task {
            try? await Task.sleep(for: .seconds(7))
            if lastDeleted?.id == m.id { withAnimation { lastDeleted = nil } }
        }
    }

    /// The internet is back: what did not work may be tried again.
    func tryFailedAgain() { if !failed.isEmpty { failed = [] } }

    /// Fewer sentences than this need no summary.
    static let enoughForSummary = 5
    /// Summaries being written right now, and those that did not work.
    @Published private(set) var summarizing: Set<String> = []
    @Published private(set) var failed: Set<String> = []

    /// Writes the summary after the end. Goes on when its screen is closed.
    /// The last sentences may still be on their way, so it waits a moment.
    func startSummary(_ id: String, wait: Bool = true) {
        guard !summarizing.contains(id), let m = manuscript(id), !m.isWaiting, m.summary == nil || m.summaryIsOutdated else { return }
        summarizing.insert(id)
        failed.remove(id)
        Task {
            if wait { try? await Task.sleep(for: .seconds(6)) }
            if let now = manuscript(id), !now.isWaiting, now.segments.count >= Self.enoughForSummary {
                do { try await summarize(id) } catch { failed.insert(id) }
            }
            summarizing.remove(id)
        }
    }

    /// The archive names every khutbah after its topic, which comes with the
    /// summary. Writes the newest missing ones, a few at a time.
    func nameNewest() {
        all.filter { $0.summary == nil && !$0.isWaiting && !failed.contains($0.id) && !summarizing.contains($0.id)
                && $0.segments.count >= Self.enoughForSummary && Date().timeIntervalSince($0.updated) > 180 }
            .prefix(3)
            .forEach { startSummary($0.id, wait: false) }
    }

    #if DEBUG
    /// Pictures of the states after the end.
    func show(_ m: Manuscript, state: String) {
        save(m)
        if state == "savedWriting" { summarizing.insert(m.id) }
        if state == "savedOffline" { failed.insert(m.id) }
    }
    #endif

    /// Asks the server for the AI summary. The live session caches one summary
    /// for everyone who was there; for older khutbahs the text is sent along.
    func summarize(_ id: String) async throws {
        guard let m = manuscript(id) else { return }
        let config = ServerConfig.current()
        guard let base = config.baseURL else { throw URLError(.badURL) }

        func post(_ path: String, body: Data?) async throws -> KhutbaSummary? {
            guard let url = URL(string: path, relativeTo: base) else { throw URLError(.badURL) }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 60
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
            req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(KhutbaSummary.self, from: data)
        }

        let lang = m.lang ?? "en"
        var summary: KhutbaSummary?
        // The server does not know what was translated afterwards.
        if let s = m.session, m.late == nil {
            summary = try? await post("v1/session/\(s)/summary?lang=\(lang)\(m.khutbah.map { "&khutbah=\($0)" } ?? "")", body: nil)
        }
        if summary == nil {
            struct Body: Encodable { let segments: [TranslatedSegment]; let lang: String }
            let body = try JSONEncoder().encode(Body(segments: m.segments, lang: lang))
            summary = try await post("v1/summarize", body: body)
        }
        guard let summary else { throw URLError(.badServerResponse) }
        // The khutbah may have gone on meanwhile, or have been deleted.
        guard var now = manuscript(id) else { return }
        now.summary = summary
        now.summarizedCount = m.segments.count
        save(now)
    }
}

// MARK: - Export (PDF and plain text)

enum ManuscriptExport {

    private static func verseText(_ v: QuranVerse, _ m: Manuscript) -> (String, String) {
        let t = QuranIndex.shared.translation(of: v, in: m.lang ?? "en")
        return (t.text, t.translator)
    }

    static func text(_ m: Manuscript) -> String {
        var out = "\(m.title)\n\(m.date.formatted(date: .long, time: .shortened))"
        if let p = m.whereabouts { out += " · \(p)" }
        out += "\n\n"
        if let s = m.summary {
            out += "\(String(localized: "Summary").uppercased())\n\(s.summary)\n\n"
            if !s.keyPoints.isEmpty { out += s.keyPoints.map { "• \($0)" }.joined(separator: "\n") + "\n\n" }
        }
        out += "\(String(localized: "Full text").uppercased())\n\n"
        for item in m.items {
            switch item {
            case .speech(_, let ar, let en): out += "\(en)\n\(ar)\n\n"
            case .unverifiedQuran(_, let ar, let en): out += "[\(String(localized: "Quran recitation")), \(String(localized: "AI translation"))] \(en)\n\(ar)\n\n"
            case .hadith(_, let h, let ar, _): out += "[\(h.source), HadeethEnc.com] \(h.german)\n\(ar)\n\n"
            case .quran(_, let vs):
                for v in vs { out += "[\(v.reference)] \(verseText(v, m).0)\n\(v.arabic)\n\n" }
            }
        }
        out += footer
        return out
    }

    private static var footer: String {
        String(localized: "Translated live with Open Khutbah. An AI made the translation, it can contain mistakes.")
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func html(_ m: Manuscript) -> String {
        let tdir = Languages.target(m.lang ?? "en").isRTL ? "rtl" : "ltr"
        func odir(_ t: String) -> String { isArabicScript(t) ? "rtl" : "ltr" }
        var body = "<h1>\(esc(m.title))</h1><p class='meta'>\(esc(m.date.formatted(date: .long, time: .shortened)))"
        if let p = m.whereabouts { body += " · \(esc(p))" }
        body += "</p>"
        if let s = m.summary {
            body += "<div class='summary' dir='\(tdir)'><h2>\(esc(String(localized: "Summary")))</h2><p>\(esc(s.summary))</p>"
            if !s.keyPoints.isEmpty {
                body += "<ul>" + s.keyPoints.map { "<li>\(esc($0))</li>" }.joined() + "</ul>"
            }
            body += "</div>"
        }
        body += "<h2>\(esc(String(localized: "Full text")))</h2>"
        for item in m.items {
            switch item {
            case .speech(_, let ar, let en):
                body += "<div class='seg'><p class='en' dir='\(tdir)'>\(esc(en))</p><p class='ar' dir='\(odir(ar))'>\(esc(ar))</p></div>"
            case .unverifiedQuran(_, let ar, let en):
                body += "<div class='quran'><p class='ref'>\(esc(String(localized: "Quran recitation"))) · \(esc(String(localized: "AI translation")))</p><p class='ar' dir='\(odir(ar))'>\(esc(ar))</p><p class='en' dir='\(tdir)'>\(esc(en))</p></div>"
            case .hadith(_, let h, let ar, _):
                body += "<div class='quran'><p class='ref'>\(esc(h.source)) · HadeethEnc.com</p><p class='ar' dir='rtl'>\(esc(ar))</p><p class='en' dir='ltr'>\(esc(h.german))</p></div>"
            case .quran(_, let vs):
                body += "<div class='quran'>"
                for v in vs {
                    let (t, who) = verseText(v, m)
                    body += "<p class='ref'>\(esc(v.reference)) · \(esc(who))</p><p class='ar q' dir='rtl'>\(esc(v.arabic))</p><p class='en' dir='\(tdir)'>\(esc(t))</p>"
                }
                body += "</div>"
            }
        }
        body += "<p class='foot'>\(esc(footer))</p>"
        return """
        <html><head><meta charset='utf-8'><style>
        body { font-family: -apple-system, Helvetica; font-size: 11pt; color: #13201A; }
        h1 { font-size: 22pt; margin-bottom: 2pt; }
        h2 { font-size: 13pt; color: #0A7A4B; margin-top: 18pt; }
        .meta { color: #4F6157; margin-top: 0; }
        .summary { background: #E8EEEA; padding: 10pt 14pt; border-radius: 8pt; }
        .seg { margin-bottom: 10pt; }
        .en { margin: 0 0 3pt 0; }
        .ar { margin: 0; color: #4F6157; font-size: 11pt; }
        [dir=rtl] { text-align: right; }
        .ar.q { color: #13201A; font-size: 14pt; }
        .quran { padding: 6pt 12pt; margin: 10pt 0; background: #E8EEEA; border-radius: 8pt; }
        .ref { color: #0A7A4B; font-weight: 600; font-size: 9pt; margin: 4pt 0; }
        .foot { color: #4F6157; font-size: 8pt; margin-top: 20pt; }
        </style></head><body>\(body)</body></html>
        """
    }

    /// Paginated A4 PDF in a temporary file.
    @MainActor
    static func pdf(_ m: Manuscript) -> URL? {
        let formatter = UIMarkupTextPrintFormatter(markupText: html(m))
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
        let printable = page.insetBy(dx: 42, dy: 48)
        renderer.setValue(NSValue(cgRect: page), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: printable), forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, page, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for i in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: i, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        let day = m.date.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Khutbah \(day).pdf")
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }
}
