import AuthenticationServices
import CryptoKit
import SwiftUI

/// Anmeldung mit Google, Discord oder Apple über den Browser (Google erlaubt keine Anmeldung in einer Web-Ansicht).
/// Ablauf wie in der Android-App: PKCE-Challenge → yourhoster.at/app-login → Rücksprung
/// `yourhoster://auth?code=…` → `POST /login/code` mit dem Verifier. Nur diese App kennt den Verifier.
final class BrowserLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    /// beim Start auf dem Main-Thread ermittelt, damit die Rückfrage des Systems nichts mehr suchen muss
    private var anchor: ASPresentationAnchor?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor ?? ASPresentationAnchor()
    }

    private static func b64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Öffnet den Browser und liefert Code + Verifier, oder nil wenn abgebrochen.
    @MainActor
    func start(provider: String, webBase: String) async throws -> (code: String, verifier: String)? {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Self.b64url(Data(bytes))
        let challenge = Self.b64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        guard let url = URL(string: "\(webBase)/app-login?challenge=\(challenge)&provider=\(provider)") else { return nil }
        anchor = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first

        return try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: "yourhoster") { callback, error in
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    cont.resume(returning: nil); return
                }
                if let error { cont.resume(throwing: error); return }
                let code = callback.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                    .queryItems?.first(where: { $0.name == "code" })?.value
                guard let code, !code.isEmpty else { cont.resume(returning: nil); return }
                cont.resume(returning: (code, verifier))
            }
            s.presentationContextProvider = self
            // eigene Browser-Sitzung des Systems: bestehende Google-Anmeldung in Safari wird genutzt
            s.prefersEphemeralWebBrowserSession = false
            self.session = s
            s.start()
        }
    }
}

extension Session {
    /// Google / Discord / Apple. true bei Erfolg.
    func loginWithBrowser(provider: String) async -> Bool {
        error = nil
        let flow = BrowserLogin()
        do {
            guard let got = try await flow.start(provider: provider, webBase: webOrigin(of: api.baseUrl)) else { return false }
            loading = true
            let res = try await api.post("/login/code", body: ["code": got.code, "verifier": got.verifier, "device": deviceName()])
            guard let token = res.data["token"] as? String, !token.isEmpty else {
                loading = false
                error = "Ungültige Antwort des Panels."
                return false
            }
            loading = false
            completeLogin(token: token, userJson: res.data["user"] as? [String: Any])
            return true
        } catch let e as ApiError {
            loading = false
            error = e.message
            return false
        } catch {
            loading = false
            self.error = "Die Anmeldung hat nicht geklappt. Bitte versuch es nochmal."
            return false
        }
    }
}
