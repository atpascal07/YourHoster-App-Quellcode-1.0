import SwiftUI
import UIKit

/// `GET /overview` – Begrüßung, Monatsverbrauch, Erste-Schritte-Karte,
/// Hinweise, Server-Liste mit Live-Status, News und Mitteilungs-Glocke.
/// 1:1 nach `OverviewScreen` der Flutter-App (Schriftgrößen & Abstände
/// aus den Material-TextStyles der Alt-App).
struct OverviewView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var data: [String: Any]?
    @State private var err: String?
    /// State-Keys pro Server-ID-String – exakt wie `_loadStates` (Flutter).
    @State private var states: [String: String] = [:]
    @State private var timer: Timer?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if err != nil {
                    FailureView(message: err ?? "Etwas ist schiefgelaufen.") {
                        Task { await load() }
                    }
                    .frame(minHeight: 380)
                } else if let data {
                    // Kopf: Übersicht (32/w800) + Begrüßung (16, muted) + Glocke.
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Übersicht")
                                .font(.system(size: 32, weight: .heavy))
                                .foregroundStyle(Brand.text)
                            let greeting = (data["greeting"] as? String) ?? ""
                            if !greeting.isEmpty {
                                Text(greeting)
                                    .font(.system(size: 16))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                        Spacer(minLength: 12)
                        NavigationLink(value: Route.notifications) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "bell")
                                    .font(.system(size: 17))
                                    .foregroundStyle(Brand.text)
                                    .frame(width: 40, height: 40)
                                    .background(Brand.cardAlt, in: Circle())
                                if (data["unread"] as? Bool) == true {
                                    Circle()
                                        .fill(Brand.error)
                                        .frame(width: 10, height: 10)
                                        .offset(x: -8, y: 8)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)

                    // Willkommen „Erste Schritte“ (immer wenn welcome != null).
                    if let welcome = data["welcome"] as? [String: Any] {
                        welcomeCard(welcome)
                            .padding(.top, 16)
                    }

                    // Hinweise – oder „Alles in Ordnung“.
                    let afterWelcome = (data["welcome"] as? [String: Any]) != nil
                    if let hints = data["hints"] as? [[String: Any]],
                       !hints.isEmpty {
                        hintsCard(hints)
                            .padding(.top, afterWelcome ? 8 : 16)
                    } else {
                        CardBox {
                            HStack(spacing: 12) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Brand.success)
                                    .frame(width: 34, height: 34)
                                    .background(Brand.success.opacity(0.15),
                                                in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Alles in Ordnung")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Brand.text)
                                    Text("Keine offenen Punkte.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                                Spacer()
                            }
                        }
                        .padding(.top, afterWelcome ? 8 : 16)
                    }

                    // „Monatlich“ – fertiger String aus der API.
                    if let monthly = data["monthly"] as? String,
                       !monthly.isEmpty {
                        CardBox {
                            Text("Monatlich")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Brand.muted)
                            Text(monthly)
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundStyle(Brand.text)
                                .padding(.top, 4)
                        }
                        .padding(.top, 16)
                    }

                    // News (eine Map → Changelog).
                    if let news = data["news"] as? [String: Any] {
                        SectionTitle("Neuigkeiten")
                        NavigationLink(value: Route.changelog) {
                            CardBox {
                                HStack(spacing: 14) {
                                    Image(systemName: "newspaper")
                                        .font(.system(size: 22))
                                        .foregroundStyle(Brand.text)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(news["title"] as? String ?? "")
                                            .font(.system(size: 16,
                                                          weight: .semibold))
                                            .foregroundStyle(Brand.text)
                                            .fixedSize(horizontal: false,
                                                       vertical: true)
                                        let sub = [
                                            ((news["version"] as? String).map {
                                                $0.isEmpty ? nil
                                                    : "Version \($0)"
                                            }) ?? nil,
                                            (news["date"] as? String).flatMap {
                                                $0.isEmpty ? nil : $0
                                            }
                                        ].compactMap { $0 }
                                            .joined(separator: " · ")
                                        if !sub.isEmpty {
                                            Text(sub)
                                                .font(.system(size: 12))
                                                .foregroundStyle(Brand.muted)
                                        }
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .imageScale(.large)
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    // Server – EINE Karte mit allen Zeilen (wie Flutter).
                    if let servers = data["servers"] as? [[String: Any]],
                       !servers.isEmpty {
                        SectionTitle("Deine Server")
                        CardBox(padding: EdgeInsets()) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(servers.enumerated()),
                                        id: \.offset) { _, s in
                                    Button {
                                        open(s)
                                    } label: {
                                        serverRow(s)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    } else {
                        CardBox {
                            Text("Du hast noch keinen Server. Bestell dir deinen ersten!")
                                .font(.system(size: 14))
                                .foregroundStyle(Brand.muted)
                        }
                        .padding(.top, 16)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: 380)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if data == nil { Task { await load() } }
            startTimer()
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    // MARK: - „Erste Schritte“ (WelcomeCard)

    private func welcomeCard(_ welcome: [String: Any]) -> some View {
        let done = welcome["done"] as? Int ?? 0
        let total = max(welcome["total"] as? Int ?? 1, 1)
        let steps = welcome["steps"] as? [[String: Any]] ?? []
        let progress = min(Double(done) / Double(total), 1)

        return CardBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Brand.info)
                        .frame(width: 34, height: 34)
                        .background(Brand.info.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Erste Schritte")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Brand.text)
                        Text("\(done) von \(total) erledigt")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    Button("Ausblenden") {
                        Task { await hideWelcome() }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .buttonStyle(.bordered)
                    .tint(Brand.cardAlt)
                    .foregroundStyle(Brand.text)
                }
                ProgressView(value: progress)
                    .tint(Brand.accent)
                    .scaleEffect(x: 1, y: 2)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, st in
                    let isDone = st["done"] as? Bool ?? false
                    Button {
                        guard !isDone else { return }
                        stepGo(st)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: isDone
                                  ? "checkmark.circle.fill" : "circle")
                                .imageScale(.medium)
                                .foregroundStyle(isDone ? Brand.success
                                                 : Brand.muted)
                            Text(st["label"] as? String ?? "")
                                .font(.system(size: 14, weight: .semibold))
                                .strikethrough(isDone)
                                .foregroundStyle(isDone ? Brand.muted
                                                 : Brand.text)
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isDone)
                }
            }
        }
    }

    private func hideWelcome() async {
        do {
            _ = try await session.api.post("/welcome/done", body: [:])
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    /// `_stepGo` der Alt-App – nur Navigation, kein POST.
    private func stepGo(_ st: [String: Any]) {
        switch st["key"] as? String {
        case "email": router.pushAccount(.profile)
        case "server": router.overviewPath.append(.shop)
        case "2fa": router.pushAccount(.security)
        case "page": router.go(.services)
        case "discord":
            if let url = st["url"] as? String, let u = URL(string: url) {
                UIApplication.shared.open(u)
            }
        default: break
        }
    }

    // MARK: - Hinweise

    private func hintsCard(_ hints: [[String: Any]]) -> some View {
        CardBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    let worst = hints.contains { ($0["level"] as? String) == "error" }
                        ? "error"
                        : hints.contains { ($0["level"] as? String) == "warning" }
                            ? "warning" : "info"
                    let tint = worst == "error" ? Brand.error
                        : worst == "warning" ? Brand.warning : Brand.info
                    Image(systemName: worst == "error" ? "exclamationmark.circle"
                          : worst == "warning" ? "exclamationmark.triangle"
                          : "info.circle")
                        .font(.system(size: 17))
                        .foregroundStyle(tint)
                        .frame(width: 34, height: 34)
                        .background(tint.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hints.count == 1 ? "1 Hinweis"
                             : "\(hints.count) Hinweise")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Brand.text)
                        Text("Bitte prüfe die folgenden Punkte.")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                    Spacer()
                }
                ForEach(Array(hints.enumerated()), id: \.offset) { _, h in
                    Button {
                        goHint(h["to"] as? String)
                    } label: {
                        HStack(spacing: 12) {
                            let lvl = h["level"] as? String
                            Image(systemName: lvl == "error" ? "xmark.circle"
                                  : lvl == "warning" ? "exclamationmark.circle"
                                  : "info.circle")
                                .imageScale(.medium)
                                .foregroundStyle(lvl == "error" ? Brand.error
                                                 : lvl == "warning"
                                                    ? Brand.warning : Brand.info)
                            Text(h["text"] as? String ?? "")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Brand.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .imageScale(.medium)
                                .foregroundStyle(Brand.muted)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// `goHintTarget` aus `links.dart`.
    private func goHint(_ to: String?) {
        guard let to else { return }
        if to.hasPrefix("web:") {
            if let u = URL(string: String(to.dropFirst(4))) {
                UIApplication.shared.open(u)
            }
            return
        }
        switch to {
        case "/account/2fa": router.pushAccount(.security)
        case "/account": router.pushAccount(.profile)
        case "/billing": router.go(.billing)
        case "/services", "/account/page": router.go(.services)
        case "/support": router.go(.support)
        case "/soon/shop": router.overviewPath.append(.shop)
        default: break
        }
    }

    // MARK: - Server-Zeile (in der Sammel-Karte)

    private func serverRow(_ s: [String: Any]) -> some View {
        let meta = [
            (s["game"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            (s["plan"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            (s["owner_name"] as? String).flatMap {
                $0.isEmpty ? nil : "von \($0)"
            }
        ].compactMap { $0 }.joined(separator: " · ")

        return HStack(spacing: 16) {
            Image(systemName: "server.rack")
                .font(.system(size: 22))
                .foregroundStyle(Brand.text)
            VStack(alignment: .leading, spacing: 4) {
                Text(s["name"] as? String ?? "")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Brand.text)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                statePill(for: s)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .imageScale(.large)
                .foregroundStyle(Brand.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    /// `_statePill` der Flutter-App: err-conn/err-host/„…“/StatePill.ofState.
    @ViewBuilder
    private func statePill(for s: [String: Any]) -> some View {
        let key = serverSid(from: s).flatMap { states[$0] }
        switch key {
        case nil, "":
            StatePill(label: "…", color: Brand.muted)
        case "err-conn":
            StatePill(label: "Keine Verbindung", color: Brand.error)
        case "err-host":
            StatePill(label: "Nicht erreichbar", color: Brand.error)
        case let k?:
            StatePill(state: k)
        default:
            StatePill(label: "…", color: Brand.muted)
        }
    }

    // MARK: - Daten

    private func load() async {
        do {
            let res = try await session.api.get("/overview")
            guard let d = res.data as? [String: Any] else { return }
            data = d
            err = nil
            await loadStates(servers: d["servers"] as? [[String: Any]] ?? [])
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }

    /// `_loadStates`: suspended → suspended, ready ≠ true → installing,
    /// sonst Status holen (`state`-Key), Fehler → err-conn / err-host.
    private func loadStates(servers: [[String: Any]]) async {
        var map: [String: String] = [:]
        await withTaskGroup(of: (String, String)?.self) { group in
            for s in servers {
                guard let sid = serverSid(from: s) else { continue }
                if (s["suspended"] as? Bool) == true {
                    map[sid] = "suspended"
                    continue
                }
                if (s["ready"] as? Bool) != true {
                    map[sid] = "installing"
                    continue
                }
                map[sid] = "unknown"
                group.addTask { @MainActor in
                    do {
                        let st = try await session.api
                            .get("/servers/\(sid)/status")
                        let state = (st.data["state"] as? String) ?? "unknown"
                        return (sid, state)
                    } catch let e as ApiError {
                        return (sid, e.offline ? "err-conn" : "err-host")
                    } catch {
                        return (sid, "err-conn")
                    }
                }
            }
            for await item in group {
                if let item { map[item.0] = item.1 }
            }
        }
        states = map
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
            Task { @MainActor in
                await loadStates(servers: data?["servers"]
                    as? [[String: Any]] ?? [])
            }
        }
    }

    private func open(_ s: [String: Any]) {
        guard s["pending"] as? Bool != true,
              let sid = serverSid(from: s) else { return }
        router.openServer(sid)
    }
}
