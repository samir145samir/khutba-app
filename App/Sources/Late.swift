import Foundation
import KhutbaCore
import Network
import SwiftUI

/// The file of one recording: every piece is in it as soon as it is written,
/// also while the phone is locked.
@MainActor
final class Journal {
    private(set) var box: Outbox
    /// Stop was tapped (or the recording ended by itself).
    var endedAt: Date?
    /// Another phone writes this khutbah at the moment: nothing is kept twice.
    var isCovered = false {
        didSet { if isCovered { change { $0.clear() } } }
    }
    private let file: URL

    private static var folder: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("outbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init(source: String, language: String) {
        box = Outbox(started: Date(), source: source, language: language)
        file = Self.folder.appendingPathComponent("\(UUID().uuidString).json")
    }

    private init(file: URL, box: Outbox) { self.file = file; self.box = box; endedAt = Date() }

    /// Recordings that iOS or an empty battery ended. Only right after the start of the app.
    static func leftovers() -> [Journal] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { f in
            guard let box = (try? Data(contentsOf: f)).flatMap({ try? JSONDecoder().decode(Outbox.self, from: $0) }) else {
                try? FileManager.default.removeItem(at: f)
                return nil
            }
            return Journal(file: f, box: box)
        }
    }

    func change(_ edit: (inout Outbox) -> Void) {
        let before = box
        edit(&box)
        guard box != before else { return }
        // Readable while the phone is locked, as soon as it was unlocked once.
        try? JSONEncoder().encode(box).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func add(_ chunk: TimedChunk) {
        guard !isCovered, let said = chunk.said, !said.text.isEmpty || !said.verses.isEmpty else { return }
        change { $0.add(WrittenPiece(id: chunk.id, text: said.text, verses: said.verses, seconds: chunk.seconds, at: chunk.at)) }
    }

    func delete() { try? FileManager.default.removeItem(at: file) }
}

/// Translates what was written without internet, for the archive: as soon as
/// there is internet while the app runs, at the latest when it is opened again.
@MainActor
final class LateTranslation: ObservableObject {
    static let shared = LateTranslation()

    /// The khutbah that is being translated right now.
    @Published private(set) var working: String?
    @Published private(set) var isOnline = true

    private let net = NWPathMonitor()
    private var task: Task<Void, Never>?
    private var again: Task<Void, Never>?

    private init() {
        net.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in
                if online && !LateTranslation.shared.isOnline { ManuscriptStore.shared.tryFailedAgain() }
                LateTranslation.shared.isOnline = online
                if online { LateTranslation.shared.wake() }
            }
        }
        net.start(queue: .main)
    }

    /// Only after the consent before the first recording does text go out by itself.
    private var agreed: Bool { UserDefaults.standard.integer(forKey: "agreedLevel") >= SendConsent.textOnly }

    private var next: Manuscript? { ManuscriptStore.shared.all.first { $0.isWaiting } }

    func wake() {
        guard task == nil, agreed, next != nil else { return }
        again?.cancel()
        task = Task {
            var failed = false
            while !failed, let m = next { failed = await !translate(m) }
            working = nil
            task = nil
            guard next != nil else { return }
            // The internet can be back without iOS saying so, or the server was the problem.
            again = Task {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { self.wake() }
            }
        }
    }

    private struct Answer: Decodable { let segments: [TranslatedSegment]; let rest: String }

    /// The next pieces of one khutbah. False: not now.
    private func translate(_ m: Manuscript) async -> Bool {
        let waiting = m.waiting ?? [], n = LateBatch.count(waiting), config = ServerConfig.current()
        guard let url = config.baseURL?.appendingPathComponent("v1/late") else { return false }
        let pieces = waiting.prefix(n).map { p -> [String: Any] in
            var text = p.text
            while text.utf16.count > 4000 { text.removeLast() }
            return ["text": text, "sec": min(max(p.seconds, 0), 60), "poor": false, "verses": Array(p.verses.prefix(30))]
        }
        let before = m.segments.suffix(15).map { s in s.verse.map { ["arabic": s.arabic, "verse": $0] } ?? ["arabic": s.arabic] }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "src": m.source ?? "ar", "lang": m.lang ?? "en", "before": before, "pieces": pieces, "final": n == waiting.count])
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return false }
        // Said only once it is true: without internet it keeps waiting.
        working = m.id
        let answer: Answer
        switch (resp as? HTTPURLResponse)?.statusCode {
        case 200:
            guard let a = try? JSONDecoder().decode(Answer.self, from: data) else { return false }
            answer = a
        case 400:
            // The server will never take these: at least the original stays readable.
            answer = Answer(segments: waiting.prefix(n).filter { !$0.text.isEmpty }.map { TranslatedSegment(arabic: $0.text, english: "…", isQuran: false) }, rest: "")
        default: return false
        }
        ManuscriptStore.shared.translated(m.id, first: waiting.prefix(n).map(\.id), segments: answer.segments, rest: answer.rest)
        return true
    }
}

/// Why a khutbah in the archive has no translation yet.
@MainActor
enum Late {
    /// Nil: nothing of it is waiting. Views that show this observe LateTranslation and ManuscriptStore.
    static func waitingText(id: String) -> String? {
        guard ManuscriptStore.shared.manuscript(id)?.isWaiting == true else { return nil }
        return reason(id: id)
    }

    fileprivate static func reason(id: String) -> String {
        let late = LateTranslation.shared
        if late.working == id { return String(localized: "Being translated") }
        return late.isOnline ? String(localized: "Waiting for the translation") : String(localized: "Waiting for internet")
    }
}

struct WaitingLabel: View {
    let id: String
    @ObservedObject private var late = LateTranslation.shared

    var body: some View { Text(verbatim: Late.reason(id: id)) }
}

/// Above the text, where the summary will be.
struct WaitingNote: View {
    let id: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            WaitingLabel(id: id).ink(.strong).foregroundStyle(InkColor.ink)
            Text("Everything is saved on your phone. The translation comes by itself as soon as you have internet and open this app.")
                .ink(.body)
                .foregroundStyle(InkColor.quiet)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
