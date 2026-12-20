import Foundation
import KhutbaCore

enum BackendError: LocalizedError {
    case notConfigured
    case http(Int, String)
    case limitReached

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "No server is set up yet. Open Settings or use Demo mode."
        case .http(let code, let msg): return "Server error \(code): \(msg)"
        case .limitReached: return "You have reached this month's free limit."
        }
    }
}

/// Talks to our own server, which holds the API keys and calls the speech and
/// translation models. The app never contains a provider key.
struct BackendClient {

    var baseURL: URL?
    var appToken: String
    var deviceID: String

    static func fromSettings() -> BackendClient {
        let defaults = UserDefaults.standard
        let info = Bundle.main.infoDictionary ?? [:]
        let urlString = defaults.string(forKey: "backendURL").flatMap { $0.isEmpty ? nil : $0 }
            ?? (info["KLBackendURL"] as? String) ?? ""
        let token = (info["KLAppToken"] as? String) ?? ""
        return BackendClient(baseURL: URL(string: urlString), appToken: token, deviceID: DeviceID.value)
    }

    private func request(_ path: String) throws -> URLRequest {
        guard let baseURL, baseURL.scheme?.hasPrefix("http") == true else { throw BackendError.notConfigured }
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(appToken, forHTTPHeaderField: "X-App-Token")
        req.setValue(deviceID, forHTTPHeaderField: "X-Device-ID")
        return req
    }

    private func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 429 { throw BackendError.limitReached }
        guard (200..<300).contains(http.statusCode) else {
            throw BackendError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    func transcribe(wav: Data) async throws -> String {
        var req = try request("v1/transcribe")
        req.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        req.httpBody = wav
        let (data, resp) = try await URLSession.shared.data(for: req)
        try check(resp, data)
        struct Out: Decodable { let text: String }
        return try JSONDecoder().decode(Out.self, from: data).text
    }

    func translate(_ body: TranslateRequest) async throws -> TranslateResponse {
        var req = try request("v1/translate")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        try check(resp, data)
        return try JSONDecoder().decode(TranslateResponse.self, from: data)
    }
}

enum DeviceID {
    static var value: String {
        let key = "deviceID"
        if let v = UserDefaults.standard.string(forKey: key) { return v }
        let v = UUID().uuidString
        UserDefaults.standard.set(v, forKey: key)
        return v
    }
}
