import SwiftUI
import UIKit

/// `GET /overview` – Begrüßung, Monatsverbrauch, Erste-Schritte-Karte,
/// Hinweise, Server-Liste mit Live-Status, News und Mitteilungs-Glocke.
/// 1:1 nach `OverviewScreen` der Flutter-App.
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
                    // Kopf: Begrüßung + Glocke mit Unread-Punkt (Flutter: Row).
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text((data["greeting"] as? String) ?? "")
                                .font(.title3)
                                .foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        NavigationLink(value: Route.notifications) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "bell")
                                    .frame(width: 34, height: 34)
                                    .background(Brand.card.opacity(0.9),
                                                in: Circle())
                                if (data["unread"] as? Bool) == true {
                                    Circle()
                                        .fill(Brand.error)
                                        .frame(width: 10, height: 10)
                                        .offset(x: 8, y: -2)
                                }
                            }
                        }
                    }
                    .padding(.top, 4)

                    // Willkommen „Erste Schritte“ (immer wenn welcome != null).
                    if let welcome = data["welcome"] as? [String: Any] {
                        welcomeCard(welcome)
                    }

                    // Hinweise – oder „Alles in Ordnung“.
                    if let hints = data["hints"] as? [[String: Any]], !hints.isEmpty {
                        hintsCard(hints)
                    } else {
                        CardBox {
                            HStack(spacing: 12) {
                                Image(systemName: "checkmark")
                                    .font(.subheadline)
                                    .foregroundStyle(Brand.success)
                                    .frame(width: 34, height: 34)
                                    .background(Brand.success.opacity(0.15),
                                                in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Alles in Ordnung")
                                        .font(.subheadline.weight(.bold))
                                    Text("Keine offenen Punkte.")
                                        .font(.caption)
                                        .foregroundStyle(Brand.muted)
                                }
                                Spacer()
                            }
                        }
                    }

                    // „Monatlich“ – fertiger String aus der API.
                    if let monthly = data["monthly"] as? String, !monthly.isEmpty {
                            CardBox {
                            Text("Monatlich")
                                .font(.caption)
                                .foregroundStyle(Brand.muted)
                            Text(monthly)
                                .font(.title.weight(.heavy))
                                .padding(.top, 2)
                        }
                    }

                    // News (eine Map → Changelog).
                    if let news = data["news"] as? [String: Any] {
                        SectionTitle("Neuigkeiten")
                        NavigationLink(value: Route.changelog) {
                            CardBox {
                                HStack(spacing: 12) {
                                    Image(systemName: "newspaper")
                                        .foregroundStyle(Color.primary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(news["title"] as? String ?? "")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.primary)
                                        let sub = [
                                            ((news["version"] as? String).map {
                                                $0.isEmpty ? nil : "Version \($0)"
                                            }) ?? nil,
                                            (news["date"] as? String).flatMap {
                                                $0.isEmpty ? nil : $0
                                            }
                                        ].compactMap { $0 }.joined(separator: " · ")
                                        if !sub.isEmpty {
                                            Text(sub)
                                                .font(.caption)
                                                .foregroundStyle(Brand.muted)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    // Server
                    if let servers = data["servers"] as? [[String: Any]],
                       !servers.isEmpty {
                        SectionTitle("Deine Server")
                        ForEach(Array(servers.enumerated()), id: \.offset) { _, s in
                            Button { open(s) } label: { serverRow(s) }
                                .buttonStyle(.plain)
                        }
                    } else {
                        CardBox {
                            Text("Du hast noch keinen Server. Bestell dir deinen ersten!")
                                .font(.subheadline)
                                .foregroundStyle(Brand.muted)
                        }
                    }

                    // News (eine Map → Changelog).
                    if let news = data["news"] as? [String: Any] {
                        SectionTitle("Neuigkeiten")
                        NavigationLink(value: Route.changelog) {
                            CardBox {
                                HStack(spacing: 12) {
                                    Image(systemName: "newspaper")
                                        .foregroundStyle(Color.primary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(news["title"] as? String ?? "")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.primary)
                                        let sub = [
                                            ((news["version"] as? String).map {
                                                $0.isEmpty ? nil : "Version \($0)"
                                            }) ?? nil,
                                            (news["date"] as? String).flatMap {
                                                $0.isEmpty ? nil : $0
                                            }
                                        ].compactMap { $0 }.joined(separator: " · ")
                                        if !sub.isEmpty {
                                            Text(sub)
                                                .font(.caption)
                                                .foregroundStyle(Brand.muted)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: 380)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await load() }
        .navigationTitle("Übersicht")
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "star.fill")
                        .font(.footnote)
                        .foregroundStyle(Brand.info)
                        .frame(width: 34, height: 34)
                        .background(Brand.info.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Erste Schritte")
                            .font(.subheadline.weight(.bold))
                        Text("\(done) von \(total) erledigt")
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    Button("Ausblenden") {
                        Task { await hideWelcome() }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                }
                ProgressView(value: progress)
                    .tint(Brand.accent)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, st in
                    let isDone = st["done"] as? Bool ?? false
                    Button {
                        guard !isDone else { return }
                        stepGo(st)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: isDone
                                  ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isDone ? Brand.success : Brand.muted)
                            Text(st["label"] as? String ?? "")
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(isDone)
                                .foregroundStyle(isDone ? Brand.muted : Color.primary)
                            Spacer()
                        }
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
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    let worst = hints.contains { ($0["level"] as? String) == "error" }
                        ? "error"
                        : hints.contains { ($0["level"] as? String) == "warning" }
                            ? "warning" : "info"
                    Image(systemName: worst == "error" ? "exclamationmark.circle"
                          : worst == "warning" ? "exclamationmark.triangle"
                          : "info.circle")
                        .foregroundStyle(worst == "error" ? Brand.error
                                         : worst == "warning" ? Brand.warning
                                         : Brand.info)
                        .frame(width: 34, height: 34)
                        .background((worst == "error" ? Brand.error
                                     : worst == "warning" ? Brand.warning
                                     : Brand.info).opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hints.count == 1 ? "1 Hinweis"
                             : "\(hints.count) Hinweise")
                            .font(.subheadline.weight(.bold))
                        Text("Bitte prüfe die folgenden Punkte.")
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    }
                    Spacer()
                }
                ForEach(Array(hints.enumerated()), id: \.offset) { _, h in
                    Button {
                        goHint(h["to"] as? String)
                    } label: {
                        HStack(spacing: 10) {
                            let lvl = h["level"] as? String
                            Image(systemName: lvl == "error" ? "xmark.circle"
                                  : lvl == "warning" ? "exclamationmark.circle"
                                  : "info.circle")
                                .foregroundStyle(lvl == "error" ? Brand.error
                                                 : lvl == "warning" ? Brand.warning
                                                 : Brand.info)
                                .imageScale(.medium)
                            Text(h["text"] as? String ?? "")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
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

    // MARK: - Server-Zeile

    @ViewBuilder
    private func serverRow(_ s: [String: Any]) -> some View {
        let meta = [
            (s["game"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            (s["plan"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            (s["owner_name"] as? String).flatMap { $0.isEmpty ? nil : "von \($0)" }
        ].compactMap { $0 }.joined(separator: " · ")

        CardBox(padding: EdgeInsets(top: 14, leading: 16,
                                   bottom: 14, trailing: 16)) {
            HStack(spacing: 12) {
                Image(systemName: "server.rack")
                    .foregroundStyle(Color.primary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s["name"] as? String ?? "")
                        .font(.subheadline.weight(.semibold))
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    }
                    statePill(for: s)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    /// `_statePill` der Flutter-App: err-conn/err-host/„…“/StatePill.ofState.
    @ViewBuilder
    private func statePill(for s: [String: Any]) -> some View {
        let key = serverId(from: s).map(String.init).flatMap { states[$0] }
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
                guard let id = serverId(from: s) else { continue }
                let key = String(id)
                if (s["suspended"] as? Bool) == true {
                    map[key] = "suspended"
                    continue
                }
                if (s["ready"] as? Bool) != true {
                    map[key] = "installing"
                    continue
                }
                map[key] = "unknown"
                group.addTask { @MainActor in
                    do {
                        let st = try await session.api.get("/servers/\(id)/status")
                        let state = (st.data["state"] as? String) ?? "unknown"
                        return (key, state)
                    } catch let e as ApiError {
                        return (key, e.offline ? "err-conn" : "err-host")
                    } catch {
                        return (key, "err-conn")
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
                await loadStates(servers: data?["servers"] as? [[String: Any]] ?? [])
            }
        }
    }

    private func open(_ s: [String: Any]) {
        guard s["pending"] as? Bool != true,
              let id = serverId(from: s) else { return }
        router.openServer(id)
    }
}
