import SwiftUI
import UIKit

/// `GET /overview` – Begrüßung, Monatsverbrauch, Willkommens-Fortschritt,
/// Server-Liste mit Live-Status (10 s), News und Hinweise.
/// 1:1 nach `OverviewScreen` der Flutter-App.
struct OverviewView: View {
    @EnvironmentObject var session: Session

    @State private var data: [String: Any]?
    @State private var err: String?
    @State private var statuses: [String: [String: Any]] = [:]
    @State private var fetchTimes: [String: Date] = [:]
    @State private var now = Date()
    @State private var timer: Timer?
    @State private var welcomedOnce = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if err != nil {
                    FailureView(message: err ?? "Etwas ist schiefgelaufen.") {
                        Task { await load(first: false) }
                    }
                    .frame(minHeight: 380)
                } else if let data {
                    Text((data["greeting"] as? String) ?? "")
                        .font(.largeTitle.weight(.bold))
                        .padding(.top, 4)

                    // Monatsverbrauch
                    SectionTitle("Diesen Monat")
                    CardBox {
                        HStack(spacing: 14) {
                            Image(systemName: "bolt.fill")
                                .font(.title2)
                                .foregroundStyle(Brand.info)
                            VStack(alignment: .leading, spacing: 2) {
                                if let cost = data["monthly"] as? [String: Any] {
                                    Text(deNum(cost["value"] as? Double ?? 0) + " €")
                                        .font(.title3.weight(.bold))
                                    Text("verbraucht")
                                        .font(.caption)
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                            Spacer()
                            Text("Details")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Brand.accent)
                        }
                    }

                    // Willkommen / Fortschritt
                    if let welcome = data["welcome"] as? [String: Any],
                       (welcome["done"] as? Int ?? 0) < (welcome["total"] as? Int ?? 0),
                       (welcome["total"] as? Int ?? 0) > 0 {
                        let done = welcome["done"] as? Int ?? 0
                        let total = welcome["total"] as? Int ?? 1
                        SectionTitle("Willkommen!")
                        CardBox {
                            Text("Du hast \(done) von \(total) Schritten erledigt")
                                .font(.subheadline)
                            ProgressView(value: Double(done), total: Double(total))
                                .tint(Brand.accent)
                                .padding(.top, 8)
                            ForEach(Array((welcome["steps"] as? [[String: Any]] ?? [])
                                .enumerated()), id: \.offset) { _, step in
                                Button {
                                    Task { await welcomeStep(step) }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "chevron.right.circle")
                                            .foregroundStyle(Brand.accent)
                                        Text(step["text"] as? String ?? "")
                                            .font(.subheadline)
                                            .foregroundStyle(Color.primary)
                                        Spacer()
                                    }
                                    .padding(.top, 10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Server
                    if let servers = data["servers"] as? [[String: Any]], !servers.isEmpty {
                        SectionTitle("Deine Server")
                        ForEach(Array(servers.enumerated()), id: \.offset) { _, s in
                            Button {
                                open(s)
                            } label: {
                                serverRow(s)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        CardBox {
                            EmptyBox(icon: "server.rack",
                                     text: "Noch keine Server – bestell deinen ersten.")
                        }
                    }

                    // News
                    if let news = data["news"] as? [[String: Any]], !news.isEmpty {
                        SectionTitle("News")
                        ForEach(Array(news.enumerated()), id: \.offset) { _, n in
                            Button {
                                if let url = n["url"] as? String, let u = URL(string: url) {
                                    UIApplication.shared.open(u)
                                }
                            } label: {
                                CardBox {
                                    Text(n["title"] as? String ?? "")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Hinweise
                    if let hints = data["hints"] as? [[String: Any]], !hints.isEmpty {
                        SectionTitle("Hinweise")
                        ForEach(Array(hints.enumerated()), id: \.offset) { _, h in
                            Button {
                                hint(h)
                            } label: {
                                CardBox {
                                    Text(h["text"] as? String ?? "")
                                        .font(.subheadline)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: 380)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await load(first: false) }
        .navigationTitle("Übersicht")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.notifications) {
                    Image(systemName: "bell")
                }
            }
        }
        .onAppear {
            if data == nil { Task { await load(first: true) } }
            startTimer()
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    // MARK: - Server-Zeile

    @ViewBuilder
    private func serverRow(_ s: [String: Any]) -> some View {
        let id = (s["id"] as? Int) ?? -1
        let key = String(id)
        let isPending = s["pending"] as? Bool ?? false

        CardBox {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(s["name"] as? String ?? "")
                        .font(.subheadline.weight(.semibold))
                    if isPending {
                        Text("Wird gerade eingerichtet …")
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    } else {
                        Text(serverMeta(s))
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                        overviewPill(s, key: key)
                    }
                }
                Spacer()
                if isPending {
                    ProgressView().scaleEffect(0.7)
                }
            }
        }
    }

    /// Status-Pille exakt wie `_serverCard` der Flutter-App:
    /// nur bei frischem Live-Status (ready, nicht pausiert, < 30 s) der
    /// eigentliche State – sonst „Keine Verbindung“ in Rot.
    @ViewBuilder
    private func overviewPill(_ s: [String: Any], key: String) -> some View {
        let ready = (s["ready"] as? Bool) ?? false
        let suspended = (s["suspended"] as? Bool) ?? false
        let sd = statuses[key]
        let stale: Bool = {
            guard let t = fetchTimes[key] else { return true }
            return now.timeIntervalSince(t) > 30
        }()
        if ready, !suspended, let sd, !stale {
            let state = (sd["status"] as? String) ?? "unknown"
            let live = ["running", "starting", "stopping", "installing"].contains(state)
            if live {
                StatePill(state: state)
            } else if state == "offline" {
                StatePill(label: "Nicht erreichbar", color: Brand.error)
            } else {
                StatePill(label: "Keine Verbindung", color: Brand.error)
            }
        } else {
            StatePill(label: "Keine Verbindung", color: Brand.error)
        }
    }

    // MARK: - Daten

    private func load(first: Bool) async {
        do {
            let res = try await session.api.get("/overview")
            guard var d = res.data as? [String: Any] else { return }
            data = d
            err = nil
            now = Date()

            // Willkommen: einmalig alle Schritte abschließen, wenn Fortschritt offen.
            if first, !welcomedOnce,
               let welcome = d["welcome"] as? [String: Any],
               (welcome["total"] as? Int ?? 0) > 0,
               (welcome["done"] as? Int ?? 0) < (welcome["total"] as? Int ?? 0) {
                welcomedOnce = true
                for step in welcome["steps"] as? [[String: Any]] ?? [] {
                    if let target = step["target"] as? String, !target.isEmpty {
                        _ = try? await session.api.post("/welcome/done",
                                                        body: ["step": target])
                    }
                }
                if let r2 = try? await session.api.get("/overview"),
                   let nd = r2.data as? [String: Any] {
                    d = nd
                    data = nd
                }
            }

            await fetchStatuses(servers: d["servers"] as? [[String: Any]] ?? [])
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }

    /// Nur `ready`-Server ohne Suspend holen – wie `_refreshStatuses`.
    private func fetchStatuses(servers: [[String: Any]]) async {
        var map = statuses
        var times = fetchTimes
        await withTaskGroup(of: (String, [String: Any])?.self) { group in
            for s in servers where (s["pending"] as? Bool) != true {
                guard let id = s["id"] as? Int else { continue }
                let ready = (s["ready"] as? Bool) ?? false
                let suspended = (s["suspended"] as? Bool) ?? false
                guard ready, !suspended else { continue }
                group.addTask { @MainActor in
                    if let r = try? await session.api.get("/servers/\(id)/status"),
                       let sd = r.data as? [String: Any] {
                        return (String(id), sd)
                    }
                    return nil
                }
            }
            for await item in group {
                if let item {
                    map[item.0] = item.1
                    times[item.0] = Date()
                }
            }
        }
        statuses = map
        fetchTimes = times
        now = Date()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
            Task { @MainActor in
                await fetchStatuses(servers: data?["servers"] as? [[String: Any]] ?? [])
            }
        }
    }

    // MARK: - Navigation (wie `goHintTarget`)

    private func open(_ s: [String: Any]) {
        guard let id = s["id"] as? Int else { return }
        if s["pending"] as? Bool == true { return }
        AppRouter.shared.openServer(id)
    }

    private func hint(_ h: [String: Any]) {
        goHintTarget(h["target"] as? String)
    }

    private func welcomeStep(_ step: [String: Any]) async {
        guard let target = step["target"] as? String else { return }
        _ = try? await session.api.post("/welcome/done", body: ["step": target])
        await load(first: false)
        goHintTarget(target)
    }

    private func goHintTarget(_ target: String?) {
        let router = AppRouter.shared
        switch target {
        case "/account/2fa": router.pushAccount(.security)
        case "/account": router.pushAccount(.profile)
        case "/billing": router.go(.billing)
        case "/services", "/account/page": router.go(.services)
        case "/support": router.go(.support)
        case "/shop": router.go(.billing)
        default: break
        }
    }
}
