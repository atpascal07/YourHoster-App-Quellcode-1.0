import Foundation

/// Ergebnis eines erfolgreichen API-Aufrufs – wie `ApiResult` in Flutter:
/// [status] ist der HTTP-Status (wichtig für das 202-Login-Format),
/// [data] der geparste JSON-Body (bei leerer/ungültiger Antwort {}).
struct ApiResult {
    let status: Int
    let data: [String: Any]
}

/// Fehler der API-Schicht – Meldungen exakt wie in der Alt-App
/// (`errors.*[0]` ‖ `message` ‖ „Etwas ist schiefgelaufen.“).
struct ApiError: Error {
    let message: String
    let status: Int?
    let data: [String: Any]?
    let offline: Bool

    init(message: String, status: Int? = nil, data: [String: Any]? = nil,
         offline: Bool = false) {
        self.message = message
        self.status = status
        self.data = data
        self.offline = offline
    }
}

/// Zentrale API-Schicht. Verhält sich exakt wie die `fetch()`-Hülle der
/// Alt-App bzw. `ApiClient` in Flutter:
/// * Header: `Accept: application/json`, bei Body `Content-Type: application/json`,
///   mit Token `Authorization: Bearer <token>`.
/// * Timeout 20 s (wie Android), kein automatischer Retry.
/// * Netzwerkfehler → `ApiError(offline)` mit „Keine Verbindung. …“.
/// * HTTP 401 mit gesetztem Token → Abmeldung + „Bitte melde dich neu an.“.
/// * Alle anderen Nicht-2xx (202 zählt als Erfolg) → Servermeldung o. Default.
final class APIClient {
    let baseUrl: String

    /// Aktuelles Bearer-Token (in-memory, wie `token` in `www/app.js`).
    var token: String?

    /// Wird bei HTTP 401 mit gesetztem Token aufgerufen (Abmeldung).
    var onUnauthorized: (() -> Void)?

    private let session: URLSession

    init(baseUrl: String) {
        self.baseUrl = baseUrl
        let config = URLSessionConfiguration.default
        // Wie die Android-App: nach 20 s ohne Antwort aufgeben, damit kein Knopf
        // bei halb toter Verbindung gesperrt bleibt (eine Anfrage höchstens 90 s).
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 90
        session = URLSession(configuration: config)
    }

    func get(_ path: String) async throws -> ApiResult {
        try await send("GET", path, body: nil, handleUnauthorized: true)
    }

    func post(_ path: String, body: [String: Any]? = nil) async throws -> ApiResult {
        try await send("POST", path, body: body, handleUnauthorized: true)
    }

    func put(_ path: String, body: [String: Any]? = nil) async throws -> ApiResult {
        try await send("PUT", path, body: body, handleUnauthorized: true)
    }

    func patch(_ path: String, body: [String: Any]? = nil) async throws -> ApiResult {
        try await send("PATCH", path, body: body, handleUnauthorized: true)
    }

    func delete(_ path: String, body: [String: Any]? = nil) async throws -> ApiResult {
        try await send("DELETE", path, body: body, handleUnauthorized: true)
    }

    private func send(_ method: String, _ path: String,
                      body: [String: Any]?,
                      handleUnauthorized: Bool) async throws -> ApiResult {
        guard let url = URL(string: baseUrl + path) else {
            throw ApiError(message: "Etwas ist schiefgelaufen.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        // Plattform und Version für die App-Statistik im Admin Center
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        req.setValue("ios/\(appVersion)", forHTTPHeaderField: "X-YH-App")
        if let t = token, !t.isEmpty {
            req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let raw: Data
        let http: HTTPURLResponse
        do {
            let (data, response) = try await session.data(for: req)
            guard let httpRes = response as? HTTPURLResponse else {
                throw ApiError(message: "Etwas ist schiefgelaufen.")
            }
            raw = data
            http = httpRes
        } catch let e as ApiError {
            throw e
        } catch let e as URLError where e.code == .timedOut {
            throw ApiError(message: "Der Server antwortet gerade nicht. Prüf dein Internet und versuch es nochmal.",
                           offline: true)
        } catch {
            throw ApiError(message: "Keine Verbindung. Prüfe dein Internet.",
                           offline: true)
        }
        return try finish(status: http.statusCode, raw: raw,
                          handleUnauthorized: handleUnauthorized)
    }

    private func finish(status: Int, raw: Data,
                        handleUnauthorized: Bool) throws -> ApiResult {
        let data = APIClient.asJson(raw)
        if status == 401, token != nil, handleUnauthorized {
            token = nil
            KeychainStore.deleteToken()
            onUnauthorized?()
            throw ApiError(message: "Bitte melde dich neu an.", status: 401,
                           data: data)
        }
        // 202 liegt im 2xx-Bereich und ist wie in der Alt-App ein Erfolg.
        if status < 200 || status > 299 {
            throw ApiError(message: APIClient.serverMessage(data),
                           status: status, data: data)
        }
        return ApiResult(status: status, data: data)
    }

    /// Leere/ungültige Antwort → {} wie `res.json()`-Fallback der Alt-App.
    static func asJson(_ raw: Data) -> [String: Any] {
        guard !raw.isEmpty,
              let obj = try? JSONSerialization.jsonObject(with: raw),
              let map = obj as? [String: Any] else { return [:] }
        return map
    }

    /// Fehlermeldung genau wie in `api()`: erstes Element des ersten
    /// `errors`-Feldes, sonst `message`, sonst der Generictext.
    static func serverMessage(_ data: [String: Any]) -> String {
        if let errors = data["errors"] as? [String: Any], !errors.isEmpty,
           let first = errors.values.first as? [Any], let item = first.first,
           let s = item as? String, !s.isEmpty {
            return s
        }
        if let message = data["message"] as? String, !message.isEmpty {
            return message
        }
        return "Etwas ist schiefgelaufen."
    }
}

/// Text of a JSON value for the screen: missing values and JSON `null` (NSNull) become "",
/// so nothing shows "<null>" (string interpolation of NSNull prints exactly that).
func jsonStr(_ value: Any?) -> String {
    guard let value, !(value is NSNull) else { return "" }
    return "\(value)"
}
