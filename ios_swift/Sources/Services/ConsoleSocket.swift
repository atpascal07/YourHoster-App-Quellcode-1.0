import Foundation

/// Live-Konsole über das WebSocket-Protokoll des Panels – exakt wie
/// `console_socket.dart` bzw. `consoleScreen()` in `www/app.js`:
/// 1. `GET /servers/{id}/console` → `{socket, token}`
/// 2. Verbinden, dann `{event: 'auth', args: [token]}` senden
/// 3. `auth success` → Ausgabe leeren, `{event: 'send logs', args: [null]}`
/// 4. Events: `console output` / `install output` / `status` /
///    `daemon message` / `token expiring|expired` → neuen Token holen
/// 5. Schließen: max. 3 Wiederverbindungsversuche, Backoff 2000×tries ms
@MainActor
final class ConsoleSocket {
    let api: APIClient
    let serverId: String

    var onOutput: ((String) -> Void)?
    var onStatusKey: ((String) -> Void)?
    var onDaemonMessage: ((String) -> Void)?
    var onStatusText: ((String) -> Void)?
    var onConnected: (() -> Void)?

    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var retry: DispatchWorkItem?
    private var tries = 0
    private var closed = false

    init(api: APIClient, serverId: String) {
        self.api = api
        self.serverId = serverId
    }

    func connect() async {
        guard !closed else { return }
        onStatusText?(tries == 0 ? "Verbinde …" : "Verbinde neu …")
        let c: ApiResult
        do {
            c = try await api.get("/servers/\(serverId)/console")
        } catch let e as ApiError {
            onStatusText?(e.message)
            return
        } catch {
            onStatusText?("Etwas ist schiefgelaufen.")
            return
        }
        guard let socket = c.data["socket"] as? String,
              let token = c.data["token"] as? String,
              let url = URL(string: socket) else {
            onStatusText?("Verbindung fehlgeschlagen.")
            return
        }
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        let s = URLSession(configuration: config)
        session = s
        let t = s.webSocketTask(with: url)
        task = t
        t.resume()
        await sendJSON(["event": "auth", "args": [token]])
        receiveLoop(token: token)
    }

    private func receiveLoop(token: String) {
        task?.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self, !self.closed else { return }
                switch result {
                case .success(.string(let raw)):
                    self.handle(raw, token: token)
                    self.receiveLoop(token: token)
                case .success(.data(let data)):
                    if let raw = String(data: data, encoding: .utf8) {
                        self.handle(raw, token: token)
                    }
                    self.receiveLoop(token: token)
                case .failure:
                    self.handleClose()
                @unknown default:
                    self.handleClose()
                }
            }
        }
    }

    private func handle(_ raw: String, token: String) {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let d = obj as? [String: Any] else { return }
        let event = d["event"] as? String
        let args = d["args"] as? [Any]
        switch event {
        case "auth success":
            tries = 0
            onConnected?()
            onStatusText?("Live verbunden")
            Task { await sendJSON(["event": "send logs", "args": [NSNull()]]) }
        case "console output", "install output":
            if let first = args?.first {
                onOutput?("\(first)")
            }
        case "status":
            if let first = args?.first {
                onStatusKey?("\(first)")
            }
        case "daemon message":
            if let first = args?.first {
                onDaemonMessage?("\(first)")
            }
        case "token expiring", "token expired":
            Task { await refreshToken() }
        default:
            break
        }
    }

    private func refreshToken() async {
        guard let c = try? await api.get("/servers/\(serverId)/console"),
              let token = c.data["token"] as? String else { return }
        await sendJSON(["event": "auth", "args": [token]])
    }

    private func handleClose() {
        guard !closed else { return }
        task = nil
        session?.invalidateAndCancel()
        session = nil
        tries += 1
        if tries > 3 {
            onStatusText?("Verbindung verloren. Zurück und nochmal öffnen.")
            return
        }
        onStatusText?("Verbinde neu …")
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in await self?.connect() }
        }
        retry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(2 * tries), execute: work)
    }

    /// Befehl senden: WS, sonst Fallback `POST /servers/{id}/command`.
    func sendCommand(_ command: String) async throws -> Bool {
        if task != nil, !closed {
            await sendJSON(["event": "send command", "args": [command]])
            return true
        }
        _ = try await api.post("/servers/\(serverId)/command",
                               body: ["command": command])
        return true
    }

    private func sendJSON(_ obj: [String: Any]) async {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { _ in }
    }

    func close() {
        closed = true
        retry?.cancel()
        task?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
        task = nil
        session = nil
    }
}
