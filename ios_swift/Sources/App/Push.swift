import SwiftUI
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

/// Push-Mitteilungen auf dem iPhone.
///
/// Weg einer Mitteilung: Panel → Firebase Cloud Messaging → Apple (APNs) → iPhone.
/// Firebase braucht dafür in der Firebase-Konsole den APNs-Schlüssel (.p8) aus dem
/// Apple-Developer-Konto. Ohne Developer-Konto (unsigniert, Sideload) gibt iOS der
/// App gar kein Push-Token – die App sagt das dann und verweist auf Web-Push.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Firebase-Projekt „yourhoster-36510“ (Werte aus GoogleService-Info.plist; nicht geheim,
        // stehen in jeder App). Direkt im Code, damit der Build keine Extra-Datei braucht.
        if FirebaseApp.app() == nil {
            let o = FirebaseOptions(googleAppID: "1:387403900972:ios:5e34c64978c33dc6590989", gcmSenderID: "387403900972")
            o.apiKey = "AIzaSyA2QEdhZBxdosFh1k-lt2qrUJtB61XI4hk"
            o.projectID = "yourhoster-36510"
            o.bundleID = Bundle.main.bundleIdentifier ?? "at.yourhoster.app"
            o.storageBucket = "yourhoster-36510.firebasestorage.app"
            FirebaseApp.configure(options: o)
        }
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        if FirebaseApp.app() != nil { Messaging.messaging().apnsToken = deviceToken }
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in PushManager.shared.gotApnsToken(hex) }
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in PushManager.shared.registrationFailed() }
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, !fcmToken.isEmpty else { return }
        Task { @MainActor in PushManager.shared.gotFcmToken(fcmToken) }
    }

    /// Mitteilung, während die App offen ist: trotzdem oben anzeigen
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    /// Auf eine Mitteilung getippt: ihren Link öffnen
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let s = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: s) else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }
}

@MainActor
final class PushManager: ObservableObject {
    static let shared = PushManager()

    enum State: Equatable {
        case unknown
        case off          // noch nicht gefragt / aus
        case denied       // in den iPhone-Einstellungen abgelehnt
        case waiting      // erlaubt, wartet auf das Token von Apple
        case on           // beim Panel angemeldet
        case unavailable(String)
    }

    @Published private(set) var state: State = .unknown
    /// gesetzt von der App, sobald jemand angemeldet ist
    weak var session: Session?

    private var apnsToken: String?
    private var fcmToken: String?
    private var sent: String?
    private var waitTask: Task<Void, Never>?

    /// Beim Start und beim Öffnen der Push-Seite: Stand der Erlaubnis holen,
    /// und wenn erlaubt, das Token (still) neu anmelden.
    func refresh() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .denied:
            state = .denied
        case .authorized, .provisional, .ephemeral:
            if state != .on { state = .waiting }
            register()
        default:
            state = .off
        }
    }

    /// „Einschalten“: fragt nach der Erlaubnis und meldet das Gerät an
    func enable() async {
        do {
            let ok = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            if !ok { state = .denied; return }
        } catch {
            state = .unavailable("Mitteilungen konnten nicht eingeschaltet werden.")
            return
        }
        state = .waiting
        register()
    }

    private func register() {
        UIApplication.shared.registerForRemoteNotifications()
        waitTask?.cancel()
        waitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard let self, !Task.isCancelled, self.state == .waiting else { return }
            self.state = .unavailable(Self.noTokenText)
        }
    }

    static let noTokenText = "Apple gibt dieser App-Version keine Push-Mitteilungen (sie braucht ein Apple-Developer-Konto). Bis dahin: yourhoster.at in Safari öffnen, „Zum Home-Bildschirm“ und dort Mitteilungen erlauben."

    func registrationFailed() {
        waitTask?.cancel()
        state = .unavailable(Self.noTokenText)
    }

    func gotApnsToken(_ hex: String) {
        apnsToken = hex
        // mit Firebase kommt gleich das FCM-Token, das wird bevorzugt
        if FirebaseApp.app() == nil { Task { await send() } }
        else {
            Messaging.messaging().token { [weak self] token, _ in
                guard let token else { return }
                Task { @MainActor in self?.gotFcmToken(token) }
            }
        }
    }

    func gotFcmToken(_ token: String) {
        fcmToken = token
        Task { await send() }
    }

    /// Token ans Panel: FCM (über Firebase), sonst das APNs-Token direkt
    private func send() async {
        guard let api = session?.api, api.token != nil else { return }
        let body: [String: Any]
        if let f = fcmToken { body = ["platform": "ios", "provider": "fcm", "token": f] }
        else if let a = apnsToken { body = ["platform": "ios", "provider": "apns", "token": a] }
        else { return }
        let key = "\(body["provider"] ?? "")\(body["token"] ?? "")"
        if sent == key && state == .on { return }
        do {
            _ = try await api.post("/push", body: body)
            sent = key
            waitTask?.cancel()
            state = .on
        } catch let e as ApiError {
            waitTask?.cancel()
            state = .unavailable(e.message)
        } catch {
            waitTask?.cancel()
            state = .unavailable("Etwas ist schiefgelaufen.")
        }
    }

    /// nach dem Anmelden: ein schon vorhandenes Token für das neue Konto anmelden
    func signedIn() async {
        sent = nil
        await refresh()
    }

    func signedOut() {
        sent = nil
        if state == .on { state = .waiting }
    }
}

/// Konto → Push-Mitteilungen
struct PushView: View {
    @EnvironmentObject var session: Session
    @ObservedObject private var push = PushManager.shared
    @State private var testing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Bei Server-Absturz, neuen Ticket-Antworten, Zahlungen und mehr.")
                    .scaledFont(14)
                    .foregroundStyle(Brand.muted)

                CardBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: icon)
                                .foregroundStyle(color)
                            Text(title)
                                .scaledFont(16, weight: .semibold)
                                .foregroundStyle(Brand.text)
                        }
                        if let detail {
                            Text(detail)
                                .scaledFont(14)
                                .foregroundStyle(Brand.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        actionButton
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Push-Mitteilungen")
        .task { await push.refresh() }
    }

    private var title: String {
        switch push.state {
        case .on: return "Push-Mitteilungen sind an"
        case .denied: return "In den iPhone-Einstellungen abgelehnt"
        case .waiting, .unknown: return "Wird eingerichtet …"
        case .off: return "Push-Mitteilungen sind aus"
        case .unavailable: return "Gerade nicht möglich"
        }
    }

    private var detail: String? {
        switch push.state {
        case .denied: return "Erlaube Mitteilungen für Your Hoster in den Einstellungen, dann kommt alles Wichtige direkt aufs iPhone."
        case .unavailable(let why): return why
        case .off: return "Schalte sie ein, dann musst du nicht ständig nachschauen."
        default: return nil
        }
    }

    private var icon: String {
        switch push.state {
        case .on: return "checkmark.circle.fill"
        case .denied, .unavailable: return "bell.slash"
        default: return "bell"
        }
    }

    private var color: Color {
        switch push.state {
        case .on: return Brand.success
        case .denied, .unavailable: return Brand.warning
        default: return Brand.accentText
        }
    }

    @ViewBuilder private var actionButton: some View {
        switch push.state {
        case .off:
            Button { Task { await push.enable() } } label: {
                Text("Einschalten").frame(maxWidth: .infinity).frame(minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(Brand.accent)
        case .denied:
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } label: {
                Text("iPhone-Einstellungen öffnen").frame(maxWidth: .infinity).frame(minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(Brand.accent)
        case .on:
            Button { Task { await test() } } label: {
                Text(testing ? "Wird gesendet …" : "Test senden").frame(maxWidth: .infinity).frame(minHeight: 44)
            }
            .buttonStyle(.bordered).tint(Brand.accentText)
            .disabled(testing)
        case .unavailable:
            Button { Task { await push.refresh() } } label: {
                Text("Nochmal versuchen").frame(maxWidth: .infinity).frame(minHeight: 44)
            }
            .buttonStyle(.bordered).tint(Brand.accentText)
        default:
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func test() async {
        guard !testing else { return }
        testing = true
        do {
            let r = try await session.api.post("/push/test", body: [:])
            ToastCenter.shared.show(jsonStr(r.data["message"]))
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        testing = false
    }
}
