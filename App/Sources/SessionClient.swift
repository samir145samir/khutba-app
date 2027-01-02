import Foundation
import KhutbaCore

/// Server address, token and session, from launch arguments (used by CI),
/// Settings, or the build configuration, in that order.
struct ServerConfig {
    var baseURL: URL?
    var token: String
    /// Fixed session (CI and debugging). Normally nil: the session is found by location.
    var fixedSessionID: String?
    var sessionID: String = ""
    var canHost: Bool
    let deviceID: String

    static func current() -> ServerConfig {
        let args = UserDefaults.standard // launch args like -backendURL x land here too
        let info = Bundle.main.infoDictionary ?? [:]
        func value(_ key: String, _ infoKey: String) -> String? {
            if let v = args.string(forKey: key), !v.isEmpty { return v }
            if let v = info[infoKey] as? String, !v.isEmpty, !v.hasPrefix("$(") { return v }
            return nil
        }
        let canHostArg = args.object(forKey: "canHost") as? String
        return ServerConfig(
            baseURL: value("backendURL", "KLBackendURL").flatMap(URL.init(string:)),
            token: value("appToken", "KLAppToken") ?? "",
            fixedSessionID: args.string(forKey: "sessionID").flatMap { $0.isEmpty ? nil : $0 },
            canHost: canHostArg.map { $0 != "0" } ?? true,
            deviceID: DeviceID.value)
    }

    var isConfigured: Bool { baseURL?.scheme?.hasPrefix("http") == true }

    func url(_ action: String) -> URL? {
        baseURL?.appendingPathComponent("v1/session/\(sessionID)/\(action)")
    }
}

struct LocateResult: Decodable {
    let session: String?
    let live: Bool?
    var name: String?
    var city: String?
    /// The service runs today (every day, or Fridays and days the owner opened).
    var open: Bool?
    /// The owner has stopped everything for now.
    var stopped: Bool?
}

/// Khutbahs the person has hidden after reporting them.
enum HiddenKhutbahs {
    private static let key = "hiddenKhutbahs"
    static func contains(_ id: String) -> Bool { (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(id) }
    static func add(_ id: String) {
        UserDefaults.standard.set(Array(((UserDefaults.standard.stringArray(forKey: key) ?? []) + [id]).suffix(20)), forKey: key)
    }
}

enum Directory {
    /// A khutbah around the cell this phone asked for.
    private struct Nearby: Decodable {
        let session: String
        let live: Bool
        let lat: Double
        let lon: Double
        let name: String?
        let city: String?
    }
    private struct NearbyAnswer: Decodable { let near: [Nearby]; let open: Bool?; let stopped: Bool? }

    /// The server's JOIN_RADIUS_M (backend/src/directory.ts).
    private static let joinRadius: Double = 150

    /// For reading along: the server learns only a cell of about 1 km and names
    /// the khutbahs around it. Which one is here is decided on this phone, by
    /// the same rule as nearest() in backend/src/directory.ts.
    static func find(_ config: ServerConfig, lat: Double, lon: Double) async throws -> LocateResult {
        let cell: [Double] = [(lat * 100).rounded() / 100, (lon * 100).rounded() / 100]
        let (data, status) = try await ask(config, body: ["cell": cell])
        if status == 200, let answer = try? JSONDecoder().decode(NearbyAnswer.self, from: data) {
            var found = pick(answer.near.filter { !HiddenKhutbahs.contains($0.session) }, lat: lat, lon: lon)
            found.open = answer.open
            found.stopped = answer.stopped
            return found
        }
        // 400 (or no list) is a server from before 25 Dec 2026: it needs the position.
        guard status == 200 || status == 400 else { throw URLError(.badServerResponse) }
        return try await locate(config, lat: lat, lon: lon, create: false)
    }

    /// Within reach, one that runs right now before one that is over, then the nearest.
    private static func pick(_ list: [Nearby], lat: Double, lon: Double) -> LocateResult {
        var best: Nearby?
        var bestDistance = Double.infinity
        for k in list {
            let d = meters(lat, lon, k.lat, k.lon)
            guard d <= joinRadius else { continue }
            let better: Bool
            if let b = best, b.live != k.live { better = k.live } else { better = d < bestDistance }
            if better { best = k; bestDistance = d }
        }
        return LocateResult(session: best?.session, live: best?.live, name: best?.name, city: best?.city)
    }

    /// The same formula as distanceMeters() on the server.
    static func meters(_ aLat: Double, _ aLon: Double, _ bLat: Double, _ bLon: Double) -> Double {
        let rad = Double.pi / 180
        let y = sin((bLat - aLat) * rad / 2)
        let x = sin((bLon - aLon) * rad / 2)
        let h = y * y + cos(aLat * rad) * cos(bLat * rad) * x * x
        return 2 * 6_371_000 * asin(min(1, h.squareRoot()))
    }

    private static func ask(_ config: ServerConfig, body: [String: Any]) async throws -> (data: Data, status: Int) {
        guard let url = config.baseURL?.appendingPathComponent("v1/locate") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Finds the live session within reach of this position; with `create`
    /// a new one is opened when there is none (used when starting to record).
    /// Sends the exact position, so only for the phone that records.
    static func locate(_ config: ServerConfig, lat: Double, lon: Double, create: Bool, place: String? = nil, city: String? = nil, isMosque: Bool = false) async throws -> LocateResult {
        var body: [String: Any] = ["lat": lat, "lon": lon, "create": create, "stats": Analytics.enabled]
        // Mosque name for the statistics (only sent by the phone that records,
        // and never a street).
        // Readers see it above the text; statistics only with "stats" (never a street).
        if create, isMosque, let place { body["place"] = place; body["mosque"] = true; body["city"] = city ?? "" }
        let passes = create ? MosquePass.near(lat: lat, lon: lon).map(\.pass) : []
        if !passes.isEmpty { body["passes"] = passes }
        let (data, status) = try await ask(config, body: body)
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(LocateResult.self, from: data)
    }

    /// This phone has translated here for a while: one more week in its pass.
    static func renewPass(_ config: ServerConfig, session: String, lat: Double, lon: Double) async -> Bool {
        guard let url = config.baseURL?.appendingPathComponent("v1/pass") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["session": session, "passes": MosquePass.near(lat: lat, lon: lon).map(\.pass)])
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let pass = try? JSONDecoder().decode(MosquePass.self, from: data) else { return false }
        MosquePass.keep(pass)
        return true
    }

    /// The fixed code for the TV of the mosque at this position. It stays the
    /// same, so the TV is set up once.
    /// Asked for connecting: opened there, the TV shows its code by itself.
    static func screenCode(_ config: ServerConfig, place: [String: Any]) async throws -> String {
        guard let url = config.baseURL?.appendingPathComponent("v1/screen") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try JSONSerialization.data(withJSONObject: place.merging(["pair": true]) { $1 })
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        struct Answer: Decodable { let code: String }
        return try JSONDecoder().decode(Answer.self, from: data).code
    }

    enum PairResult { case paired(shown: Bool), wrongCode, tooMany }

    /// Pairs this phone with the TV that shows this code (backend/src/pairing.ts).
    /// `session`: the khutbah this phone records right now; the TV takes it over.
    static func pair(_ config: ServerConfig, code: String, session: String?) async throws -> PairResult {
        guard let url = config.baseURL?.appendingPathComponent("v1/tv/pair") else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try JSONSerialization.data(withJSONObject: session.map { ["code": code, "session": $0] } ?? ["code": code])
        let (data, resp) = try await URLSession.shared.data(for: req)
        switch (resp as? HTTPURLResponse)?.statusCode {
        case 200:
            PairedTV.isPaired = true
            struct Answer: Decodable { let taken: Bool? }
            return .paired(shown: (try? JSONDecoder().decode(Answer.self, from: data))?.taken == true)
        case 404: return .wrongCode
        case 409, 429: return .tooMany
        default: throw URLError(.badServerResponse)
        }
    }

    enum TVProblem: Error { case notConnected }

    /// How this phone's TV looks, or a change to it. Nil: nobody chose anything yet.
    static func tvLook(_ config: ServerConfig, change: TVLook?) async throws -> TVLook? {
        guard let url = config.baseURL?.appendingPathComponent("v1/tv/look") else { throw URLError(.badURL) }
        struct Body: Codable { var look: TVLook? }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        req.httpBody = try JSONEncoder().encode(Body(look: change))
        let (data, resp) = try await URLSession.shared.data(for: req)
        switch (resp as? HTTPURLResponse)?.statusCode {
        case 200: return try JSONDecoder().decode(Body.self, from: data).look
        case 410: throw TVProblem.notConnected   // the TV has forgotten its phones
        default: throw URLError(.badServerResponse)
        }
    }

    /// The khutbah in which a paired phone records, at the place of the one it
    /// reads right now. No position needed.
    static func own(_ config: ServerConfig, near session: String) async throws -> LocateResult {
        let (data, status) = try await ask(config, body: ["session": session, "create": true, "stats": Analytics.enabled])
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(LocateResult.self, from: data)
    }

    /// Reports a khutbah. True when the server has it.
    static func report(_ config: ServerConfig, session: String, reason: String, note: String, lang: String, text: [String]) async -> Bool {
        guard let url = config.baseURL?.appendingPathComponent("v1/report") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")   // only against floods, not kept with the report
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "session": session, "reason": reason, "note": note, "lang": lang, "text": text.suffix(6).map { String($0.prefix(600)) }])
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }

    /// The code a mosque shows on its TV -> the khutbah it belongs to.
    static func find(code: String, _ config: ServerConfig) async throws -> String? {
        guard let base = config.baseURL?.appendingPathComponent("v1/code"),
              var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw URLError(.badURL) }
        comps.queryItems = [URLQueryItem(name: "c", value: code)]
        guard let url = comps.url else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(LocateResult.self, from: data).session
    }
}

/// This phone was paired with a TV. The TV can end that without the phone
/// knowing; the server then treats it like any other.
enum PairedTV {
    static var isPaired: Bool {
        get { UserDefaults.standard.bool(forKey: "pairedTV") }
        set { UserDefaults.standard.set(newValue, forKey: "pairedTV") }
    }
}

/// Where this phone has often translated. The server signs it and keeps no copy
/// (backend/src/pass.ts); a known phone goes before a stranger's.
struct MosquePass: Codable {
    let pass: String
    let lat: Double
    let lon: Double

    private static let key = "mosquePasses"

    static var all: [MosquePass] {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([MosquePass].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(Array(newValue.suffix(10))), forKey: key) }
    }

    /// Only those of this place: the server learns nothing about other mosques.
    static func near(lat: Double, lon: Double) -> [MosquePass] {
        all.filter { Directory.meters(lat, lon, $0.lat, $0.lon) <= 150 }
    }

    static func keep(_ new: MosquePass) {
        all = all.filter { Directory.meters(new.lat, new.lon, $0.lat, $0.lon) > 150 } + [new]
    }
}

enum ServerMessage {
    /// `gap`: seconds since the last sound that reached the server was spoken.
    case role(isHost: Bool, gap: Double?)
    case backlog([TranslatedSegment], pending: String, khutbah: String?, idle: TimeInterval)
    case segments([TranslatedSegment])
    case pending(String)
    case listeners(Int, live: Bool)
    /// A new khutbah begins at the same place.
    case reset(khutbah: String?)
    /// Today's budget of the free service is used up.
    case limit
    /// No Friday any more, or the owner has stopped everything for now.
    case closed(stopped: Bool)
    /// The owner took this khutbah down.
    case removed
    /// This khutbah has had its 90 minutes.
    case timeUp
    /// The server forgot this place (hours later): look for the khutbah again.
    case gone
    /// This khutbah belongs to phones paired with the TV, and none is here:
    /// this phone needs another one to translate.
    case elsewhere
    case sound(ok: Bool, unclear: Bool)
}

/// WebSocket connection to the live session, with automatic reconnect and a
/// heartbeat that also reports how loud this phone hears the imam.
final class SessionClient: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {

    var onMessage: (@Sendable (ServerMessage) -> Void)?
    var onConnectionChange: (@Sendable (Bool) -> Void)?
    /// Current microphone level, read for each heartbeat.
    var levelProvider: (@Sendable () -> Float)?

    private let config: ServerConfig
    private var session: URLSession!
    private var task: URLSessionWebSocketTask?
    private var heartbeat: Timer?
    /// Last answer to a ping (main thread): a dead line can look open for minutes.
    private var answered = Date()
    private var stopped = false
    /// The person tapped "Start recording"; resent after every reconnect.
    private(set) var wantsToHost = false
    /// The line is open (as far as iOS knows).
    private(set) var isUp = false
    private var retryDelay: TimeInterval = 1

    init(config: ServerConfig) {
        self.config = config
        super.init()
        // Everything here happens on the main thread.
        session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
    }

    func connect() {
        stopped = false
        guard let base = config.url("ws"),
              var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return }
        comps.scheme = comps.scheme == "https" ? "wss" : "ws"
        comps.queryItems = [
            URLQueryItem(name: "device", value: config.deviceID),
            URLQueryItem(name: "lang", value: Languages.currentTarget),
            URLQueryItem(name: "src", value: Languages.currentSource),
            URLQueryItem(name: "canHost", value: wantsToHost ? "1" : "0"),
            URLQueryItem(name: "ch", value: "app"),
            URLQueryItem(name: "stats", value: Analytics.enabled ? "1" : "0"),
            URLQueryItem(name: "rw", value: Analytics.enabled ? Analytics.readWeekCategory() : nil),
        ]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url)
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        let t = session.webSocketTask(with: req)
        task = t
        t.resume()
        receive(on: t)
        DispatchQueue.main.async { self.startHeartbeat() }
    }

    func setCanHost(_ value: Bool) {
        wantsToHost = value
        task?.send(.string("{\"type\":\"canHost\",\"value\":\(value)}")) { _ in }
    }

    func setLanguage(_ code: String) {
        task?.send(.string("{\"type\":\"lang\",\"value\":\"\(code)\"}")) { _ in }
    }

    func disconnect() {
        stopped = true
        isUp = false
        heartbeat?.invalidate()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session.finishTasksAndInvalidate()   // it holds on to this object otherwise
    }

    private func receive(on t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            guard let self, t === self.task else { return }
            switch result {
            case .success(let message):
                if case .string(let text) = message { self.handle(text) }
                self.receive(on: t)
            case .failure:
                self.connectionLost()
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return }
        func segments(_ key: String) -> [TranslatedSegment] {
            guard let arr = obj[key],
                  let d = try? JSONSerialization.data(withJSONObject: arr) else { return [] }
            return (try? JSONDecoder().decode([TranslatedSegment].self, from: d)) ?? []
        }
        let msg: ServerMessage?
        switch type {
        case "role": msg = .role(isHost: (obj["role"] as? String) == "host", gap: (obj["gapMs"] as? Double).map { $0 / 1000 })
        case "backlog": msg = .backlog(segments("segments"), pending: obj["pending"] as? String ?? "", khutbah: obj["khutbah"] as? String,
                                      idle: (obj["idleMs"] as? Double ?? 0) / 1000)
        case "segments": msg = .segments(segments("segments"))
        case "pending": msg = .pending(obj["arabic"] as? String ?? "")
        case "stats": msg = .listeners(obj["listeners"] as? Int ?? 0, live: obj["live"] as? Bool ?? false)
        case "reset": msg = .reset(khutbah: obj["khutbah"] as? String)
        case "removed": msg = .removed
        case "notice" where obj["removed"] as? Bool == true: msg = nil   // for older apps
        case "notice": msg = obj["code"] as? String == "closed" ? .closed(stopped: obj["stopped"] as? Bool ?? false) : obj["code"] as? String == "time" ? .timeUp : .limit
        case "gone": msg = .gone
        case "elsewhere": msg = .elsewhere
        case "sound": msg = .sound(ok: obj["ok"] as? Bool ?? true, unclear: obj["unclear"] as? Bool ?? false)
        default: msg = nil
        }
        if let msg { onMessage?(msg) }
    }

    private func connectionLost() {
        isUp = false
        onConnectionChange?(false)
        task = nil
        guard !stopped else { return }
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 15)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.stopped else { return }
            self.connect()
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didOpenWithProtocol protocol: String?) {
        retryDelay = 1
        isUp = true
        onConnectionChange?(true)
        if wantsToHost { setCanHost(true) }
    }

    private func startHeartbeat() {
        heartbeat?.invalidate()
        answered = Date()
        heartbeat = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            guard let self, let t = self.task else { return }
            let level = self.levelProvider?() ?? 0
            t.send(.string("{\"type\":\"heartbeat\",\"level\":\(level)}")) { _ in }
            if Date().timeIntervalSince(self.answered) > 30 {
                self.answered = Date()
                t.cancel(with: .goingAway, reason: nil)   // receive() fails, and the app connects anew
                return
            }
            t.sendPing { [weak self] error in
                guard error == nil else { return }
                DispatchQueue.main.async { [weak self] in self?.answered = Date() }
            }
        }
    }

    // MARK: Host uploads

    enum UploadResult {
        case ok, notHost, failed(UploadPolicy.Failure)

        /// Whatever it answered, it has got what was sent.
        var reachedServer: Bool { if case .failed(.network) = self { return false } else { return true } }
    }

    /// `chunkID` stays the same when a chunk is sent again, so the server
    /// never counts it twice.
    /// `within`: seconds after which it counts as not sent.
    func upload(wav: Data, chunkID: String, spokenAt: Date, trace: String? = nil, within: TimeInterval? = nil) async -> UploadResult {
        let sending = Task { await self.post("audio", body: wav, contentType: "audio/wav", trace: trace, chunkID: chunkID, spokenAt: spokenAt) }
        let limit = within.map { s in Task { try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)); sending.cancel() } }
        defer { limit?.cancel() }
        return await sending.value
    }

    /// The phone wrote the text itself: only that goes out. `poor`: it could
    /// not understand this piece (then the text is empty).
    func sendText(_ said: TimedChunk.Said, seconds: Double, chunkID: String, spokenAt: Date, trace: String? = nil) async -> UploadResult {
        // The server counts UTF-16 and takes 4000; 22 s of speech have about 400.
        var text = said.text
        while text.utf16.count > 4000 { text.removeLast() }
        var o: [String: Any] = ["text": text, "sec": (min(max(seconds, 0), 60) * 10).rounded() / 10, "poor": said.poor, "unclear": said.unclear, "stop": said.stop]
        if let why = said.noVerses { o["noVerses"] = why }
        if !said.verses.isEmpty { o["verses"] = Array(said.verses.prefix(30)) }
        guard let body = try? JSONSerialization.data(withJSONObject: o) else { return .failed(.status(400)) }
        return await post("text", body: body, contentType: "application/json", trace: trace, chunkID: chunkID, spokenAt: spokenAt)
    }

    /// Test run: marks the start/stop on the server right away (before any speech).
    func testMark(_ event: String, trace: String) async {
        _ = await post("testmark", body: Data("{\"event\":\"\(event)\"}".utf8), contentType: "application/json", trace: trace)
    }

    func end() async -> UploadResult {
        await post("end", body: Data(), contentType: "application/json")
    }

    private func post(_ action: String, body: Data, contentType: String, trace: String? = nil,
                      chunkID: String? = nil, spokenAt: Date? = nil) async -> UploadResult {
        guard let url = config.url(action) else { return .failed(.status(404)) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 45
        req.httpBody = body
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.setValue(config.token, forHTTPHeaderField: "X-App-Token")
        req.setValue(config.deviceID, forHTTPHeaderField: "X-Device-ID")
        if let trace { req.setValue(trace, forHTTPHeaderField: "X-Test-Trace") }
        if let chunkID { req.setValue(chunkID, forHTTPHeaderField: "X-Chunk-ID") }
        if let spokenAt { req.setValue(String(max(0, Int(Date().timeIntervalSince(spokenAt) * 1000))), forHTTPHeaderField: "X-Audio-Age-Ms") }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 409 { return .notHost }
            if (200..<300).contains(code) { return .ok }
            if code == 503, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let why = obj["code"] as? String {
                return .failed(why == "limit" ? .limitReached : why == "closed" || why == "time" ? .over : .status(code))
            }
            return .failed(.status(code))
        } catch {
            return .failed(.network)
        }
    }
}

enum DeviceID {
    static var value: String {
        let key = "deviceID"
        if let v = UserDefaults.standard.string(forKey: key) { return v }
        let v = UUID().uuidString.lowercased()
        UserDefaults.standard.set(v, forKey: key)
        return v
    }
}
