import SwiftUI
import UIKit
import CoreImage

// ── Panel-Links (openPanelLink/openPanel der Flutter-App) ───────────────────

func webOriginOf(_ apiBase: String) -> String {
    var s = apiBase
    while s.hasSuffix("/") { s.removeLast() }
    if s.hasSuffix("/api/v1/app") { s = String(s.dropLast("/api/v1/app".count)) }
    return s
}

/// `POST /handoff {path}` → URL im Browser öffnen (Panel-Seiten ohne
/// App-Entsprechung, z. B. /admin).
@MainActor
func openPanel(session: Session, path: String) async {
    do {
        let r = try await session.api.post("/handoff", body: ["path": path])
        if let urlStr = r.data["url"] as? String, !urlStr.isEmpty,
           let u = URL(string: urlStr) {
            _ = await UIApplication.shared.open(u)
        }
    } catch {
        // Meldung optional, kein Crash (wie Flutter).
    }
}

/// `openPanelLink()` der Flutter-App: Panel-Notification-Links öffnen die
/// passende App-Seite; unbekannte Panel-Pfade gehen über /handoff.
@MainActor
func openPanelLink(_ raw: String?, session: Session,
                  router: AppRouter) {
    guard let raw, !raw.isEmpty else { return }
    let origin = webOriginOf(session.api.baseUrl)
    var path = raw
    if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
        guard let uri = URL(string: raw) else { return }
        if !raw.hasPrefix(origin) {
            UIApplication.shared.open(uri)
            return
        }
        path = uri.path
    }

    if let m = path.firstMatch(pattern: #"^/tickets/(\d+)"#) {
        router.tab = .support
        if router.supportPath.last != .ticket(m) {
            router.supportPath.append(.ticket(m))
        }
        return
    }
    if let m = path.firstMatch(pattern: #"^/servers/([0-9a-zA-Z]{26})"#) {
        router.openServer(m)
        return
    }
    if path.hasPrefix("/tickets") {
        router.tab = .support
    } else if path.hasPrefix("/servers") {
        router.tab = .services
    } else if path.hasPrefix("/billing") || path.hasPrefix("/checkout") {
        router.tab = .billing
    } else if path.hasPrefix("/dashboard") {
        router.tab = .overview
    } else if path.hasPrefix("/security") {
        router.pushAccount(.security)
    } else if path.hasPrefix("/account/api") {
        router.pushAccount(.tokens)
    } else if path.hasPrefix("/account") {
        router.pushAccount(.profile)
    } else if path.hasPrefix("/order") {
        router.tab = .billing
        if router.billingPath.last != .shop {
            router.billingPath.append(.shop)
        }
    } else if path.hasPrefix("/changelog") {
        router.pushAccount(.changelog)
    } else if path.hasPrefix("/ideen") {
        router.pushAccount(.ideas)
    } else if path.hasPrefix("/guthaben") {
        router.tab = .billing
        if router.billingPath.last != .wallet {
            router.billingPath.append(.wallet)
        }
    } else if path.hasPrefix("/hilfe") {
        router.tab = .support
        if router.supportPath.last != .help {
            router.supportPath.append(.help)
        }
    } else {
        Task { await openPanel(session: session, path: path) }
    }
}

extension String {
    /// Erste Gruppe des ersten Treffers einer Regex (nil wenn keiner).
    func firstMatch(pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: self,
                                    range: NSRange(startIndex..., in: self)),
              let r = Range(m.range(at: 1), in: self) else { return nil }
        return String(self[r])
    }
}

// ── Konto-Tab – GET /me ─────────────────────────────────────────────────────

private let appVersion = "1.0.0"

struct AccountView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var u: [String: Any] { d["user"] as? [String: Any] ?? [:] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Konto")
                        .font(.system(size: 32, weight: .heavy))
                    Text("\(u["email"] ?? "")")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.muted)

                    CardBox(padding: EdgeInsets()) {
                        Button {
                            router.pushAccount(.profile)
                        } label: {
                            HStack(spacing: 14) {
                                avatarView(size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(u["name"] ?? "")")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Brand.text)
                                    Text(sinceLine())
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .imageScale(.large)
                                    .foregroundStyle(Brand.muted)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    let role = "\(u["role"] ?? "")"
                    if role == "admin" || role == "support" {
                        CardBox(padding: EdgeInsets()) {
                            Button {
                                router.pushAccount(.team)
                            } label: {
                                rowLabel(icon: "shield",
                                         title: "Team-Modus",
                                         sub: "Tickets, Nodes, Server")
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            Button {
                                router.pushAccount(.notifications)
                            } label: {
                                rowLabel(
                                    icon: "bell",
                                    title: "Mitteilungen",
                                    sub: unread > 0
                                        ? "\(unread) ungelesen"
                                        : "Alles gelesen")
                            }
                            .buttonStyle(.plain)
                            rowLabel(icon: "paperplane",
                                     title: "Push-Mitteilungen",
                                     sub: "In dieser Version nicht verfügbar")
                            Toggle(isOn: Binding(
                                get: { d["server_alerts"] as? Bool ?? false },
                                set: { _ in Task { await toggleAlerts() } }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Server-Warnungen")
                                        .font(.system(size: 16,
                                                      weight: .semibold))
                                    Text(d["server_alerts"] as? Bool == true
                                         ? "An: bei Absturz, vollem Speicher, Backup-Fehler"
                                         : "Aus")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                            .tint(Brand.accent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            navRow("person", "Profil",
                                   "Name, E-Mail, Bild") {
                                router.pushAccount(.profile)
                            }
                            navRow("doc.plaintext", "Rechnungsadresse",
                                   "Steht auf deinen Rechnungen") {
                                router.pushAccount(.address)
                            }
                            navRow("creditcard", "Guthaben",
                                   "Aufladen, Gutscheine, Freunde einladen") {
                                router.tab = .billing
                                if router.billingPath.last != .wallet {
                                    router.billingPath.append(.wallet)
                                }
                            }
                            navRow("lock.shield", "Sicherheit",
                                   u["two_factor"] as? Bool == true
                                    ? "Zwei-Faktor aktiv"
                                    : "Zwei-Faktor ist aus") {
                                router.pushAccount(.security)
                            }
                            navRow("chevron.left.forwardslash.chevron.right",
                                   "API-Zugänge & Geräte",
                                   "Wer auf dein Konto zugreift") {
                                router.pushAccount(.tokens)
                            }
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            navRow("questionmark.circle", "Hilfe-Center",
                                   "Anleitungen und häufige Fragen") {
                                router.tab = .support
                                if router.supportPath.last != .help {
                                    router.supportPath.append(.help)
                                }
                            }
                            navRow("newspaper", "Neuigkeiten",
                                   "Was sich zuletzt geändert hat") {
                                router.pushAccount(.changelog)
                            }
                            navRow("star", "Ideen & Wünsche",
                                   "Funktionen vorschlagen und voten") {
                                router.pushAccount(.ideas)
                            }
                            webRow("globe", "Serverliste",
                                   "Server unserer Kunden", "/server-liste")
                            webRow("doc.plaintext", "AGB", nil,
                                   "/legal/terms")
                            webRow("lock", "Datenschutz", nil,
                                   "/legal/privacy")
                            webRow("info.circle", "Impressum", nil,
                                   "/legal/imprint")
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        Button {
                            Task { await logout() }
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                    .foregroundStyle(Brand.error)
                                    .frame(width: 24)
                                Text("Abmelden")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Brand.error)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Your Hoster App \(appVersion)")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private var unread: Int {
        (d["unread"] as? NSNumber)?.intValue ?? 0
    }

    @ViewBuilder
    private func rowLabel(icon: String, title: String,
                          sub: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(Brand.text)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Brand.text)
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .imageScale(.large)
                .foregroundStyle(Brand.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func navRow(_ icon: String, _ title: String, _ sub: String?,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(icon: icon, title: title, sub: sub ?? "")
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func webRow(_ icon: String, _ title: String, _ sub: String?,
                        _ path: String) -> some View {
        let base = webOriginOf(session.api.baseUrl)
        Button {
            if let u = URL(string: base + path) {
                UIApplication.shared.open(u)
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Brand.text)
                    if let sub {
                        Text(sub)
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                Image(systemName: "arrow.up.forward")
                    .imageScale(.large)
                    .foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func avatarView(size: CGFloat) -> some View {
        let avatar = "\(u["avatar"] ?? "")"
        let initials = "\(u["initials"] ?? "")"
            .isEmpty ? "\(u["name"] ?? "?")".prefix(2).uppercased()
                     : "\(u["initials"] ?? "")"
        if avatar.hasPrefix("http"), let url = URL(string: avatar) {
            AsyncImage(url: url) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Circle().fill(Brand.cardAlt)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
        } else {
            Circle()
                .fill(Brand.cardAlt)
                .frame(width: size, height: size)
                .overlay(Text(initials)
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(Brand.text))
        }
    }

    private func sinceLine() -> String {
        let created = "\(u["created_at"] ?? "")"
        let months = ["Januar", "Februar", "März", "April", "Mai", "Juni",
                      "Juli", "August", "September", "Oktober", "November",
                      "Dezember"]
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let dt = df.date(from: created)
            ?? ISO8601DateFormatter().date(from: created)
            ?? df.date(from: created.replacingOccurrences(of: "Z", with: ""))
        if let dt {
            let c = Calendar.current
            let m = c.component(.month, from: dt)
            let y = c.component(.year, from: dt)
            return "Kunde seit \(months[m - 1]) \(y)"
        }
        return ""
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/me")
            d = r.data as? [String: Any] ?? [:]
            if let userDict = r.data["user"] as? [String: Any],
               let newUser = User(json: userDict) {
                session.setUser(newUser)
            }
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func toggleAlerts() async {
        do {
            let r = try await session.api.put(
                "/alerts",
                body: ["server_alerts": !(d["server_alerts"] as? Bool ?? false)])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func logout() async {
        let ok = await confirmAsk(title: "Abmelden?", okLabel: "Abmelden")
        guard ok else { return }
        await session.logout()
    }
}

// ── Profil – GET/PUT /account, Avatar, Verify, Delete ───────────────────────

struct ProfileView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var saving = false
    @State private var err: String?
    @State private var name = ""
    @State private var email = ""
    @State private var changelogMails = false
    @State private var newsletter = false

    private var verified: Bool { d["verified"] as? Bool ?? false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text(verified ? "E-Mail bestätigt"
                                 : "E-Mail noch nicht bestätigt")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    CardBox {
                        HStack(spacing: 16) {
                            let avatar = "\(d["avatar"] ?? "")"
                            if avatar.hasPrefix("http"),
                               let url = URL(string: avatar) {
                                AsyncImage(url: url) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    Circle().fill(Brand.cardAlt)
                                }
                                .frame(width: 72, height: 72)
                                .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(Brand.cardAlt)
                                    .frame(width: 72, height: 72)
                                    .overlay(Text(name.prefix(2).uppercased())
                                        .font(.system(size: 26, weight: .bold)))
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Button {
                                    ToastCenter.shared.show(
                                        "Bildauswahl folgt mit der nächsten Aktualisierung.")
                                } label: {
                                    Label("Bild wählen", systemImage: "plus")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                                if !avatar.isEmpty && !avatar.hasPrefix("http") {
                                    Button {
                                        Task { await removeAvatar() }
                                    } label: {
                                        Text("Bild entfernen")
                                            .font(.subheadline.weight(.semibold))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.bordered)
                                    .foregroundStyle(Brand.error)
                                }
                            }
                            Spacer()
                        }
                    }

                    if !verified {
                        CardBox {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Image(systemName: "envelope.badge")
                                        .foregroundStyle(Brand.warning)
                                    Text("Bitte bestätige deine E-Mail-Adresse")
                                        .font(.system(size: 15))
                                }
                                Text("Ohne Bestätigung kannst du nichts bestellen.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Button {
                                    Task { await verify() }
                                } label: {
                                    Text("Link nochmal senden")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }

                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Benutzername")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                TextField("Benutzername", text: $name)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                    .onChange(of: name) { nv in
                                        if nv.count > 32 {
                                            name = String(nv.prefix(32))
                                        }
                                    }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("E-Mail")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                TextField("E-Mail", text: $email)
                                    .textFieldStyle(.roundedBorder)
                                    .keyboardType(.emailAddress)
                                    .textContentType(.emailAddress)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                            }
                            Toggle(isOn: $changelogMails) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Neuigkeiten per E-Mail")
                                        .font(.system(size: 16))
                                    Text("Wenn es neue Funktionen gibt")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                            .tint(Brand.accent)
                            Toggle(isOn: $newsletter) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Newsletter")
                                        .font(.system(size: 16))
                                    Text("Angebote und News, höchstens ein paar Mal im Jahr")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                            .tint(Brand.accent)
                            Button {
                                Task { await save() }
                            } label: {
                                if saving {
                                    ProgressView().frame(maxWidth: .infinity)
                                } else {
                                    Text("Speichern")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(saving)
                        }
                    }

                    let discord = "\(d["discord"] ?? "")"
                    if !discord.isEmpty {
                        CardBox(padding: EdgeInsets()) {
                            HStack(spacing: 14) {
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .foregroundStyle(Brand.text)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Discord verknüpft")
                                        .font(.system(size: 16,
                                                      weight: .semibold))
                                    Text(discord)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                    }

                    if d["can_delete"] as? Bool == true {
                        CardBox(padding: EdgeInsets()) {
                            Button {
                                Task { await deleteAccount() }
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "trash")
                                        .foregroundStyle(Brand.error)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Konto löschen")
                                            .font(.system(size: 16,
                                                          weight: .semibold))
                                            .foregroundStyle(Brand.error)
                                        Text("Geht erst, wenn alle Abos beendet sind")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Brand.muted)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/account")
            d = r.data as? [String: Any] ?? [:]
            name = "\(d["name"] ?? "")"
            email = "\(d["email"] ?? "")"
            changelogMails = d["changelog_mails"] as? Bool ?? false
            newsletter = d["newsletter"] as? Bool ?? false
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        let body: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespaces),
            "email": email.trimmingCharacters(in: .whitespaces),
            "changelog_mails": changelogMails,
            "newsletter": newsletter
        ]
        let mailChanged = email.trimmingCharacters(in: .whitespaces)
            .lowercased() != "\(d["email"] ?? "")".lowercased()
        if mailChanged {
            guard await formSheet(
                title: "E-Mail ändern",
                text: "Bestätige mit deinem Passwort. Danach schicken wir dir einen Bestätigungslink.",
                fields: [
                    SheetField(name: "current_password", label: "Passwort",
                               kind: .password)
                ],
                button: "Ändern",
                submit: { v in
                    var b = body
                    b["current_password"] = v["current_password"] ?? ""
                    do {
                        _ = try await self.session.api.put("/account",
                                                           body: b)
                        return nil
                    } catch let e as ApiError { return e.message }
                    catch { return "Etwas ist schiefgelaufen." }
                }
            ) != nil else { return }
            await load()
        } else {
            do {
                let r = try await session.api.put("/account", body: body)
                ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
                await load()
            } catch let e as ApiError {
                ToastCenter.shared.show(e.message, error: true)
            } catch {
                ToastCenter.shared.show("Etwas ist schiefgelaufen.",
                                        error: true)
            }
        }
    }

    private func verify() async {
        do {
            let r = try await session.api.post("/account/verify", body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func removeAvatar() async {
        do {
            let r = try await session.api.post("/account/avatar",
                                               body: ["remove": true])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func deleteAccount() async {
        let username = "\(d["name"] ?? "")"
        guard await formSheet(
            title: "Konto endgültig löschen?",
            text: "Dein Konto und alle Daten werden gelöscht. Rechnungen bleiben für die Buchhaltung. Tippe zur Bestätigung deinen Benutzernamen „\(username)“.",
            fields: [
                SheetField(name: "confirm", label: "Benutzername"),
                SheetField(name: "current_password", label: "Passwort",
                           kind: .password)
            ],
            button: "Konto löschen",
            danger: true,
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/account/delete",
                        body: ["confirm": v["confirm"] ?? "",
                               "current_password":
                                v["current_password"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await session.logout()
        ToastCenter.shared.show("Konto gelöscht")
    }
}

// ── Rechnungsadresse – GET /account, PUT /account/billing ───────────────────

struct AddressView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var saving = false
    @State private var err: String?
    @State private var bn = ""
    @State private var bc = ""
    @State private var bs = ""
    @State private var bz = ""
    @State private var bo = ""
    @State private var country = ""
    @State private var vat = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Steht auf deinen Rechnungen.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    CardBox {
                        VStack(alignment: .leading, spacing: 10) {
                            field("Name", text: $bn)
                            field("Firma (optional)", text: $bc)
                            field("Straße und Hausnummer", text: $bs)
                            HStack(spacing: 10) {
                                field("PLZ", text: $bz, number: true)
                                field("Ort", text: $bo)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Land")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                let countries = (d["countries"]
                                    as? [String: String]) ?? [:]
                                Picker("Land", selection: $country) {
                                    Text("Kein Land").tag("")
                                    ForEach(countries.keys.sorted(),
                                            id: \.self) { k in
                                        Text(countries[k] ?? k).tag(k)
                                    }
                                }
                                .pickerStyle(.menu)
                            }
                            field("UID-Nummer (optional, z. B. ATU12345678)",
                                  text: $vat)
                            Button {
                                Task { await save() }
                            } label: {
                                if saving {
                                    ProgressView().frame(maxWidth: .infinity)
                                } else {
                                    Text("Speichern")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(saving)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Rechnungsadresse")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func field(_ label: String, text: Binding<String>,
                       number: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Brand.muted)
            TextField(label, text: text)
                .textFieldStyle(.roundedBorder)
                .keyboardType(number ? .numbersAndPunctuation : .default)
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/account")
            d = r.data as? [String: Any] ?? [:]
            let b = d["billing"] as? [String: Any] ?? [:]
            bn = "\(b["billing_name"] ?? "")"
            bc = "\(b["billing_company"] ?? "")"
            bs = "\(b["billing_street"] ?? "")"
            bz = "\(b["billing_zip"] ?? "")"
            bo = "\(b["billing_city"] ?? "")"
            country = "\(b["billing_country"] ?? "")"
            vat = "\(b["vat_id"] ?? "")"
            if country.isEmpty,
               let countries = d["countries"] as? [String: String],
               let first = countries.keys.sorted().first {
                country = first
            }
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        func orNull(_ v: String) -> Any {
            let t = v.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? NSNull() : t
        }
        let body: [String: Any] = [
            "billing_name": orNull(bn),
            "billing_company": orNull(bc),
            "billing_street": orNull(bs),
            "billing_zip": orNull(bz),
            "billing_city": orNull(bo),
            "vat_id": orNull(vat),
            "billing_country": orNull(country)
        ]
        do {
            let r = try await session.api.put("/account/billing", body: body)
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            dismiss()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        saving = false
    }
}

// ── Sicherheit – GET /security, Passwort, 2FA, Passkeys, Events ─────────────

struct SecurityView: View {
    @EnvironmentObject var session: Session

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var twoFactor: Bool { d["two_factor"] as? Bool ?? false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Anmeldung und Geräte")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            navRow("key", "Passwort ändern",
                                   "Gilt auch fürs Game-Panel") {
                                Task { await changePassword() }
                            }
                            if twoFactor {
                                navRow("number", "Neue Wiederherstellungscodes",
                                       "\(d["recovery_left"] ?? 0) übrig") {
                                    Task { await newCodes() }
                                }
                                navRow("shield.slash", "Zwei-Faktor ausschalten",
                                       nil, danger: true) {
                                    Task { await twoFactorOff() }
                                }
                            } else {
                                navRow("shield.checkered",
                                       "Zwei-Faktor einschalten",
                                       "Mit einer Authenticator-App") {
                                    Task { await twoFactorOn() }
                                }
                            }
                            navRow("rectangle.portrait.and.arrow.right",
                                   "Alle anderen Geräte abmelden",
                                   "Browser und andere Handys") {
                                Task { await logoutOthers() }
                            }
                        }
                    }

                    let passkeys = (d["passkeys"] as? [[String: Any]]) ?? []
                    if !passkeys.isEmpty {
                        SectionTitle("Passkeys")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(passkeys.indices, id: \.self) { i in
                                    passkeyRow(passkeys[i])
                                }
                            }
                        }
                        Text("Neue Passkeys legst du im Browser an.")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                            .padding(.leading, 4)
                    }

                    SectionTitle("Letzte Anmeldungen")
                    CardBox(padding: EdgeInsets()) {
                        let events = (d["events"] as? [[String: Any]]) ?? []
                        if events.isEmpty {
                            Text("Noch keine.")
                                .font(.system(size: 15))
                                .foregroundStyle(Brand.muted)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(events.indices, id: \.self) { i in
                                    eventRow(events[i])
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Sicherheit")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func navRow(_ icon: String, _ title: String, _ sub: String?,
                        danger: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .foregroundStyle(danger ? Brand.error : Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(danger ? Brand.error : Brand.text)
                    if let sub {
                        Text(sub)
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                if !danger {
                    Image(systemName: "chevron.right")
                        .imageScale(.large)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func passkeyRow(_ p: [String: Any]) -> some View {
        let last = "\(p["last_used"] ?? "")"
        var sub = "seit \(p["created"] ?? "")"
        if !last.isEmpty { sub += " · zuletzt \(last)" }
        return Button {
            Task { await passkeyActions(p) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "key")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(p["name"] ?? "")")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .imageScale(.large)
                    .foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func eventRow(_ e: [String: Any]) -> some View {
        let ok = e["ok"] as? Bool ?? false
        var parts = ["\(e["date"] ?? "")", "\(e["ip"] ?? "")"]
        if !ok { parts.append("fehlgeschlagen") }
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 14) {
            Image(systemName: ok ? "checkmark.circle" : "xmark.circle")
                .foregroundStyle(ok ? Brand.success : Brand.error)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(e["device"] ?? "")")
                    .font(.system(size: 16))
                    .foregroundStyle(Brand.text)
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func changePassword() async {
        _ = await formSheet(
            title: "Passwort ändern",
            text: "Mindestens 10 Zeichen mit Buchstaben und Zahlen. Andere Geräte werden danach abgemeldet.",
            fields: [
                SheetField(name: "current_password",
                           label: "Aktuelles Passwort", kind: .password),
                SheetField(name: "password", label: "Neues Passwort",
                           kind: .password),
                SheetField(name: "password_confirmation",
                           label: "Neues Passwort wiederholen",
                           kind: .password)
            ],
            button: "Speichern",
            submit: { v in
                do {
                    _ = try await self.session.api.put(
                        "/security/password", body: v)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        )
    }

    private func logoutOthers() async {
        guard await confirmAsk(
            title: "Andere Geräte abmelden?",
            message: "Alle Browser und anderen App-Geräte müssen sich neu anmelden. Dieses Gerät bleibt angemeldet.",
            okLabel: "Abmelden") else { return }
        do {
            let r = try await session.api.post("/security/logout-others",
                                               body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func twoFactorOn() async {
        var setup: [String: Any]?
        let ok = await formSheet(
            title: "Zwei-Faktor einschalten",
            text: "Bestätige zuerst mit deinem Passwort.",
            fields: [
                SheetField(name: "current_password", label: "Passwort",
                           kind: .password)
            ],
            button: "Weiter",
            submit: { v in
                do {
                    let r = try await self.session.api.post(
                        "/security/two-factor",
                        body: ["current_password":
                                v["current_password"] ?? ""])
                    setup = r.data as? [String: Any]
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        )
        guard ok != nil, let setup else { return }
        let uri = "\(setup["uri"] ?? "")"
        let secret = "\(setup["secret"] ?? "")"
        let result = await twoFactorSetupSheet(uri: uri, secret: secret) { code in
            do {
                let r = try await self.session.api.post(
                    "/security/two-factor/confirm",
                    body: ["code": code])
                let codes = (r.data["recovery_codes"] as? [String]) ?? []
                return (codes, nil)
            } catch let e as ApiError {
                return (nil, e.message)
            } catch {
                return (nil, "Etwas ist schiefgelaufen.")
            }
        }
        if case .done(let codes) = result {
            if !codes.isEmpty { showRecoveryCodes(codes) }
            await load()
        }
    }

    private func twoFactorOff() async {
        guard await formSheet(
            title: "Zwei-Faktor ausschalten?",
            text: "Dein Konto ist dann nur noch mit dem Passwort geschützt.",
            fields: [
                SheetField(name: "current_password", label: "Passwort",
                           kind: .password)
            ],
            button: "Ausschalten",
            danger: true,
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/security/two-factor/disable",
                        body: ["current_password":
                                v["current_password"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func newCodes() async {
        guard await formSheet(
            title: "Neue Wiederherstellungscodes",
            text: "Die alten Codes funktionieren danach nicht mehr.",
            fields: [
                SheetField(name: "current_password", label: "Passwort",
                           kind: .password)
            ],
            button: "Erstellen",
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/security/recovery-codes",
                        body: ["current_password":
                                v["current_password"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func passkeyActions(_ p: [String: Any]) async {
        guard let pid = p["id"] else { return }
        let name = "\(p["name"] ?? "")"
        let created = "\(p["created"] ?? "")"
        let sheet = UIAlertController(
            title: name, message: "Passkey seit \(created)",
            preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Umbenennen", style: .default) { _ in
            Task {
                _ = await formSheet(
                    title: "Passkey umbenennen",
                    fields: [SheetField(name: "name", label: "Name",
                                        value: name)],
                    button: "Speichern",
                    submit: { v in
                        do {
                            _ = try await self.session.api.patch(
                                "/security/passkeys/\(pid)",
                                body: ["name": v["name"] ?? ""])
                            return nil
                        } catch let e as ApiError { return e.message }
                        catch { return "Etwas ist schiefgelaufen." }
                    }
                )
                await load()
            }
        })
        sheet.addAction(UIAlertAction(title: "Entfernen", style: .destructive) { _ in
            Task {
                let ok = await formSheet(
                    title: "Passkey entfernen?",
                    fields: [SheetField(name: "current_password",
                                        label: "Passwort", kind: .password)],
                    button: "Entfernen",
                    danger: true,
                    submit: { v in
                        do {
                            _ = try await self.session.api.post(
                                "/security/passkeys/\(pid)/delete",
                                body: ["current_password":
                                        v["current_password"] ?? ""])
                            return nil
                        } catch let e as ApiError { return e.message }
                        catch { return "Etwas ist schiefgelaufen." }
                    }
                )
                if ok != nil { await load() }
            }
        })
        sheet.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
        topViewController()?.present(sheet, animated: true)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/security")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── API-Zugänge & Geräte – GET/POST/DELETE /tokens ──────────────────────────

struct TokensView: View {
    @EnvironmentObject var session: Session

    @State private var tokens: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    private let abil: [String: String] = [
        "read": "lesen", "power": "starten/stoppen",
        "backups": "Backups", "app": "App"
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, tokens.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && tokens.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Apps und Skripte mit Zugriff auf dein Konto")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    Button {
                        Task { await create() }
                    } label: {
                        Label("API-Token erstellen", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)

                    if tokens.isEmpty {
                        EmptyBox(icon: "chevron.left.forwardslash.chevron.right",
                                 text: "Keine Zugänge.")
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(tokens.indices, id: \.self) { i in
                                    tokenRow(tokens[i])
                                }
                            }
                        }
                    }

                    let base = session.api.baseUrl
                        .replacingOccurrences(of: "/app", with: "")
                    Text("Mit API-Tokens steuerst du deine Server aus eigenen Skripten: \(base)/api/v1")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("API & Geräte")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if tokens.isEmpty && err == nil { Task { await load() } } }
    }

    private func tokenRow(_ t: [String: Any]) -> some View {
        let isCurrent = t["current"] as? Bool ?? false
        let isApp = t["app"] as? Bool ?? false
        let abilities = ((t["abilities"] as? [String]) ?? [])
            .map { abil[$0] ?? $0 }
            .joined(separator: ", ")
        var line1 = "…\(t["hint"] ?? "") · \(abilities)"
        if abilities.isEmpty { line1 = "…\(t["hint"] ?? "")" }
        var line2 = t["last_used"] != nil
            ? "zuletzt \(t["last_used"] ?? "")" : "noch nie benutzt"
        let expires = "\(t["expires"] ?? "")"
        if !expires.isEmpty { line2 += " · läuft ab \(expires)" }
        let title = "\(t["name"] ?? "")\(isCurrent ? " · dieses Gerät" : "")"

        return Button {
            Task { await remove(t) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isApp ? "server.rack"
                                        : "chevron.left.forwardslash.chevron.right")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                    Text(line1)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                    Text(line2)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Spacer()
                if !isCurrent {
                    Image(systemName: "xmark.circle")
                        .foregroundStyle(Brand.error)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/tokens")
            tokens = (r.data["tokens"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func create() async {
        var newToken: String?
        let created = await formSheet(
            title: "API-Token erstellen",
            fields: [
                SheetField(name: "name", label: "Name, z. B. „Discord-Bot“"),
                SheetField(name: "abilities", label: "Darf zusätzlich zum Lesen",
                           kind: .checks, options: [
                               "power": "Server starten, stoppen, neu starten",
                               "backups": "Backups erstellen"
                           ]),
                SheetField(name: "expires", label: "Gültig", kind: .select,
                           value: "90",
                           options: ["30": "30 Tage", "90": "90 Tage",
                                     "365": "1 Jahr",
                                     "never": "Unbegrenzt"]),
                SheetField(name: "current_password", label: "Dein Passwort",
                           kind: .password)
            ],
            button: "Erstellen",
            submit: { v in
                do {
                    let r = try await self.session.api.post("/tokens",
                                                            body: v)
                    newToken = "\(r.data["token"] ?? "")"
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        )
        guard created != nil else { return }
        if let token = newToken, !token.isEmpty {
            let alert = UIAlertController(
                title: "Dein neuer Token",
                message: "Kopier ihn jetzt, er wird nicht noch einmal angezeigt.\n\(token)",
                preferredStyle: .actionSheet)
            alert.addAction(UIAlertAction(title: "Kopieren", style: .default) { _ in
                UIPasteboard.general.string = token
                ToastCenter.shared.show("Kopiert")
            })
            alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
            topViewController()?.present(alert, animated: true)
        }
        await load()
    }

    private func remove(_ t: [String: Any]) async {
        if t["current"] as? Bool == true {
            ToastCenter.shared.show(
                "Das ist dieses Gerät. Zum Abmelden: Konto → Abmelden.")
            return
        }
        let isApp = t["app"] as? Bool == true
        guard await confirmAsk(
            title: "„\(t["name"] ?? "")“ entfernen?",
            message: isApp ? "Das Gerät wird abgemeldet."
                           : "Skripte mit diesem Token funktionieren sofort nicht mehr.",
            okLabel: "Entfernen") else { return }
        do {
            _ = try await session.api.delete("/tokens/\(t["id"] ?? "")")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Ideen & Wünsche – GET/POST /ideas, POST /ideas/{id}/vote ────────────────

struct IdeasView: View {
    @EnvironmentObject var session: Session

    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let err, items.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Was sollen wir als Nächstes bauen?")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    Button {
                        Task { await create() }
                    } label: {
                        Label("Idee vorschlagen", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .padding(.bottom, 4)

                    if items.isEmpty {
                        EmptyBox(icon: "star",
                                 text: "Noch keine Ideen. Sei der oder die Erste!")
                    } else {
                        ForEach(items.indices, id: \.self) { i in
                            ideaCard(items[i])
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Ideen & Wünsche")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
    }

    private func tone(_ status: String) -> Color {
        switch status {
        case "planned": return Brand.accent
        case "doing": return Brand.warning
        case "done": return Brand.success
        case "declined": return Brand.error
        default: return Brand.muted
        }
    }

    private func ideaCard(_ x: [String: Any]) -> some View {
        let voted = x["voted"] as? Bool ?? false
        let closed = x["closed"] as? Bool ?? false
        let body_ = "\(x["body"] ?? "")"
        let note = "\(x["team_note"] ?? "")"
        let status = "\(x["status"] ?? "")"

        return CardBox {
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 0) {
                    Button {
                        Task { await vote(x) }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(voted ? Brand.accent : Brand.muted)
                            .frame(width: 44, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(closed)
                    Text("\(x["votes"] ?? 0)")
                        .font(.system(size: 15, weight: .heavy))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(x["title"] ?? "")")
                        .font(.system(size: 15, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(x["status_label"] ?? "")")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tone(status))
                    if !body_.isEmpty {
                        Text(body_)
                            .font(.system(size: 13))
                            .foregroundStyle(Brand.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !note.isEmpty {
                        Text("Team: \(note)")
                            .font(.system(size: 13))
                            .foregroundStyle(Brand.accentText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/ideas")
            items = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func vote(_ x: [String: Any]) async {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard let iid = (x["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api.post("/ideas/\(iid)/vote", body: [:])
            if let i = items.firstIndex(where: {
                ($0["id"] as? NSNumber)?.intValue == iid
            }) {
                items[i]["voted"] = r.data["voted"]
                items[i]["votes"] = r.data["votes"]
            }
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func create() async {
        guard await formSheet(
            title: "Neue Idee",
            text: "Andere können dafür stimmen. Wir sagen dir Bescheid, wenn es geplant oder fertig ist.",
            fields: [
                SheetField(name: "title", label: "Was wünschst du dir?"),
                SheetField(name: "body", label: "Details (optional)")
            ],
            button: "Vorschlagen",
            submit: { v in
                let body_ = (v["body"] as? String) ?? ""
                do {
                    _ = try await self.session.api.post(
                        "/ideas",
                        body: ["title": v["title"] ?? "",
                               "body": body_.isEmpty ? NSNull() : body_])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }
}

// ── Mitteilungen – GET /notifications, POST /notifications/read ─────────────

struct NotificationsView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let err, items.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else if items.isEmpty {
                    EmptyBox(icon: "bell",
                             text: "Keine Mitteilungen.")
                        .padding(.top, 40)
                } else {
                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            ForEach(items.indices, id: \.self) { i in
                                row(items[i])
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Mitteilungen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
    }

    private func row(_ n: [String: Any]) -> some View {
        let read = n["read"] as? Bool ?? false
        return Button {
            openPanelLink("\(n["url"] ?? "")", session: session, router: router)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "bell")
                    .foregroundStyle(read ? Brand.muted : Brand.accent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(n["title"] ?? "")")
                        .font(.system(size: 16,
                                      weight: read ? .regular : .semibold))
                        .foregroundStyle(Brand.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(n["body"] ?? "")")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(n["date"] ?? "")")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/notifications")
            items = (r.data["notifications"] as? [[String: Any]]) ?? []
            if items.contains(where: { $0["read"] as? Bool != true }) {
                _ = try? await session.api.post("/notifications/read",
                                                body: [:])
            }
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Neuigkeiten – GET /changelog ────────────────────────────────────────────

struct ChangelogView: View {
    @EnvironmentObject var session: Session

    @State private var entries: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, entries.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && entries.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Was sich bei Your Hoster geändert hat")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    if entries.isEmpty {
                        EmptyBox(icon: "newspaper",
                                 text: "Noch keine Einträge.")
                    } else {
                        ForEach(entries.indices, id: \.self) { i in
                            entryCard(entries[i])
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Neuigkeiten")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if entries.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private func entryCard(_ e: [String: Any]) -> some View {
        let version = "\(e["version"] ?? "")"
        let date = "\(e["date"] ?? "")"
        let head = version.isEmpty ? date : "Version \(version) · \(date)"
        VStack(alignment: .leading, spacing: 4) {
            Text(head)
                .font(.system(size: 12))
                .foregroundStyle(Brand.muted)
            Text("\(e["title"] ?? "")")
                .font(.system(size: 17, weight: .bold))
            HtmlTextView(html: "\(e["html"] ?? "")")
                .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/changelog")
            entries = (r.data["entries"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── 2FA-Setup-Sheet (QR + Code) und Wiederherstellungscodes ────────────────

enum TFASetupResult {
    case cancelled
    case done([String])
}

/// QR-Code aus einem String (CoreImage).
func qrImage(_ string: String) -> UIImage? {
    guard let data = string.data(using: .utf8),
          let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
    filter.setValue(data, forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let out = filter.outputImage?
        .transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
    return UIImage(ciImage: out)
}

/// Sheet „Mit der Authenticator-App verbinden“ wie Flutter-AlertDialog:
/// QR, Schlüssel, Link, Code-Eingabe mit Fehlerinline.
@MainActor
func twoFactorSetupSheet(
    uri: String,
    secret: String,
    confirm: @escaping (String) async -> ([String]?, String?)
) async -> TFASetupResult {
    await withCheckedContinuation { cont in
        let state = TFAState()
        let host = UIHostingController(rootView: TFASetupView(
            uri: uri, secret: secret, state: state,
            confirm: { code in
                let (codes, err) = await confirm(code)
                if let codes {
                    topViewController()?.dismiss(animated: true) {
                        cont.resume(returning: .done(codes))
                    }
                    return true
                }
                state.error = err
                state.busy = false
                return false
            },
            cancel: {
                topViewController()?.dismiss(animated: true) {
                    cont.resume(returning: .cancelled)
                }
            }))
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.prefersGrabberVisible = false
        }
        topViewController()?.present(host, animated: true)
    }
}

@MainActor
final class TFAState: ObservableObject {
    @Published var busy = false
    @Published var error: String?
}

struct TFASetupView: View {
    let uri: String
    let secret: String
    @ObservedObject var state: TFAState
    let confirm: (String) async -> Bool
    let cancel: () -> Void

    @State private var code = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Mit der Authenticator-App verbinden")
                    .font(.system(size: 19, weight: .bold))
                Text("Scanne den Code (z. B. Google Authenticator, Microsoft Authenticator oder 2FAS) oder gib den Schlüssel ein.")
                    .font(.system(size: 14))
                    .foregroundStyle(Brand.muted)
                if !uri.isEmpty, let img = qrImage(uri) {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 170, height: 170)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.white)
                }
                Text(secret.grouped)
                    .font(.system(size: 15).monospaced())
                    .frame(maxWidth: .infinity, alignment: .center)
                if !uri.isEmpty {
                    Button {
                        if let u = URL(string: uri) {
                            UIApplication.shared.open(u)
                        }
                    } label: {
                        Text("In Authenticator-App öffnen")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("6-stelliger Code aus der App")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                    TextField("000000", text: $code)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .onChange(of: code) { nv in
                            if nv.count > 8 { code = String(nv.prefix(8)) }
                        }
                }
                if let e = state.error {
                    Text(e)
                        .font(.system(size: 13))
                        .foregroundStyle(Brand.error)
                }
                HStack(spacing: 10) {
                    Button("Abbrechen", action: cancel)
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    Button {
                        state.busy = true
                        state.error = nil
                        let v = code.trimmingCharacters(in: .whitespaces)
                        Task { _ = await confirm(v) }
                    } label: {
                        if state.busy {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("Einschalten")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .disabled(state.busy
                              || code.trimmingCharacters(
                                in: .whitespaces).count < 6)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
    }
}

private extension String {
    /// Schlüssel in Viererblöcken (wie Flutter `.{4}`-Gruppierung).
    var grouped: String {
        var out = ""
        for (i, ch) in enumerated() {
            if i > 0 && i % 4 == 0 { out += " " }
            out.append(ch)
        }
        return out
    }
}

/// „Wiederherstellungscodes“ – Sheet mit „Alle kopieren“.
@MainActor
func showRecoveryCodes(_ codes: [String]) {
    let alert = UIAlertController(
        title: "Wiederherstellungscodes",
        message: "Einmalig notieren – so funktioniert der Login ohne Authenticator-App:\n\n"
            + codes.joined(separator: "  "),
        preferredStyle: .actionSheet)
    alert.addAction(UIAlertAction(title: "Alle kopieren", style: .default) { _ in
        UIPasteboard.general.string = codes.joined(separator: "\n")
        ToastCenter.shared.show("Kopiert")
    })
    alert.addAction(UIAlertAction(title: "Fertig", style: .cancel))
    topViewController()?.present(alert, animated: true)
}
