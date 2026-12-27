import Foundation
import UIKit

/// Basis-URL des Panel-App-API (unverändert).
let defaultApiBase = "https://yourhoster.at/api/v1/app"

/// Web-Herkunft aus der API-Basis ableiten („WEB“ der Alt-App).
func webOrigin(of apiBase: String) -> String {
    apiBase.replacingOccurrences(of: #"/api/v1/app/?$"#, with: "", options: .regularExpression)
}

/// Gerätename für den `device`-Parameter des Logins – iOS = Modell
/// („iPhone“/„iPad“), auf40 Zeichen begrenzt wie `deviceName()` in Flutter.
func deviceName() -> String {
    let model = UIDevice.current.model.trimmingCharacters(in: .whitespaces)
    if model.isEmpty { return "Handy" }
    return String(model.prefix(40))
}

/// Session-Verwaltung – Logik identisch zu `AuthController` (Flutter) bzw.
/// `loginScreen()`/`signOut()` der Alt-App: Token speichern, 202-Zweistufen-
/// Login, 401-Abmeldung.
@MainActor
final class Session: ObservableObject {
    enum Status {
        case unknown
        case unauthenticated
        case authenticated
    }

    @Published private(set) var status: Status = .unknown
    @Published private(set) var user: User?
    @Published var loading = false
    @Published var error: String?
    @Published var twoFactorPending = false

    let api = APIClient(baseUrl: defaultApiBase)

    init() {
        api.onUnauthorized = { [weak self] in
            Task { @MainActor in self?.sessionExpired() }
        }
    }

    /// Start: Token vorhanden? → Session wiederherstellen (ohne `/me`,
    /// genau wie `restore()` in Flutter).
    func restore() async {
        guard let token = KeychainStore.readToken(), !token.isEmpty else {
            status = .unauthenticated
            return
        }
        api.token = token
        status = .authenticated
    }

    /// Login mit optionalem 2FA-Code. true bei vollständigem Erfolg.
    func login(email: String, password: String, code: String?) async -> Bool {
        loading = true
        error = nil
        twoFactorPending = false
        do {
            var body: [String: Any] = [
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                "password": password,
                "device": deviceName(),
            ]
            let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { body["code"] = trimmed }
            let res = try await api.post("/login", body: body)
            if res.status == 202, res.data["two_factor"] as? Bool == true {
                loading = false
                twoFactorPending = true
                return false
            }
            guard let token = res.data["token"] as? String, !token.isEmpty else {
                loading = false
                error = "Ungültige Antwort des Panels."
                return false
            }
            loading = false
            completeLogin(token: token, userJson: res.data["user"] as? [String: Any])
            return true
        } catch let e as ApiError {
            // Manche Fehlerwege liefern two_factor im Fehler-Body (wie Alt-App).
            if e.data?["two_factor"] as? Bool == true {
                loading = false
                twoFactorPending = true
                return false
            }
            loading = false
            error = e.message
            return false
        } catch {
            // self.error: der nackte catch bindet ein eigenes `error`!
            loading = false
            self.error = "Etwas ist schiefgelaufen."
            return false
        }
    }

    /// Token speichern und in die App wechseln (Passwort- und Browser-Anmeldung)
    func completeLogin(token: String, userJson: [String: Any]?) {
        KeychainStore.writeToken(token)
        api.token = token
        user = userJson.flatMap { User(json: $0) }
        status = .authenticated
    }

    /// Abmeldung (bewusst) – `POST /logout`, dann Login-Screen.
    func logout() async {
        if api.token != nil {
            _ = try? await api.post("/logout", body: [:])
        }
        api.token = nil
        KeychainStore.deleteToken()
        user = nil
        twoFactorPending = false
        error = nil
        status = .unauthenticated
    }

    /// Session abgelaufen (HTTP 401) – wie `sessionExpired()`.
    func sessionExpired() {
        api.token = nil
        KeychainStore.deleteToken()
        user = nil
        twoFactorPending = false
        error = "Bitte melde dich neu an."
        status = .unauthenticated
    }

    /// Profil aktualisieren (nach `/me` oder Profil-Speichern).
    func setUser(_ newUser: User) {
        user = newUser
    }

    /// Fehler quittieren.
    func clearError() {
        if error != nil { error = nil }
    }
}
