import SwiftUI

/// `GET /servers` – eingerichtete, gemeinsame und ausstehende Server,
/// „Jetzt bestellen“ → Shop. Status-Pillen wie `_refreshStatuses`/`_serverRow`
/// der Flutter-App (Fetch `/servers/{id}/status`, Key `state`).
struct ServicesView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var data: [String: Any]?
    @State private var err: String?
    @State private var rowStates: [Int: (label: String, color: Color)] = [:]
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if err != nil {
                        FailureView(message: err ?? "Etwas ist schiefgelaufen.") {
                            Task { await load() }
                        }
                        .frame(minHeight: 380)
                    } else if let data {
                        if let shared = data["shared"] as? [[String: Any]],
                           !shared.isEmpty {
                            SectionTitle("Geteilte Server")
                            ForEach(Array(shared.enumerated()), id: \.offset) { _, s in
                                row(s)
                            }
                        }
                        if let servers = data["servers"] as? [[String: Any]] {
                            if !servers.isEmpty {
                                SectionTitle("Deine Server")
                            }
                            ForEach(Array(servers.enumerated()), id: \.offset) { _, s in
                                row(s)
                            }
                            if servers.isEmpty {
                                CardBox {
                                    EmptyBox(icon: "server.rack",
                                             text: "Noch keine Server – bestell deinen ersten.")
                                }
                            }
                        }
                        if let pending = data["pending"] as? [[String: Any]],
                           !pending.isEmpty {
                            SectionTitle("Einrichtung")
                            ForEach(Array(pending.enumerated()), id: \.offset) { _, p in
                                CardBox {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(p["name"] as? String ?? "Dein Server")
                                                .font(.subheadline.weight(.semibold))
                                            if (p["status"] as? String) == "failed" {
                                                Text("Einrichtung fehlgeschlagen – wir kümmern uns darum.")
                                                    .font(.caption)
                                                    .foregroundStyle(Brand.error)
                                            } else {
                                                Text("Wird gerade eingerichtet …")
                                                    .font(.caption)
                                                    .foregroundStyle(Brand.muted)
                                            }
                                            Text(serverMeta(p))
                                                .font(.caption2)
                                                .foregroundStyle(Brand.muted)
                                        }
                                        Spacer()
                                        ProgressView().scaleEffect(0.7)
                                    }
                                }
                            }
                        }
                        SectionTitle("")
                        Button {
                            path.append(.shop)
                        } label: {
                            CardBox {
                                HStack(spacing: 12) {
                                    Image(systemName: "cart")
                                        .foregroundStyle(Brand.accent)
                                    Text("Jetzt bestellen")
                                        .fontWeight(.semibold)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: 380)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
            .navigationTitle("Dienste")
            .toolbar {
                Button {
                    path.append(.shop)
                } label: {
                    Image(systemName: "plus.circle")
                        .imageScale(.large)
                }
            }
            .navigationDestination(for: Route.self) { route in
                destination(route)
            }
            .onAppear {
                if data == nil { Task { await load() } }
            }
            .onReceive(router.$pendingServer) { id in
                if let id {
                    path.append(.server(id))
                    router.pendingServer = nil
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .server(let id):
            ServerDetailView(serverId: id)
        case .console(let id):
            ConsoleView(serverId: id)
        case .sub(let sub, let id):
            SubPlaceholderView(title: sub.title, serverId: id)
        case .shop:
            ShopView()
        case .ticketNew:
            TicketNewView()
        default:
            EmptyView()
        }
    }

    // MARK: - Zeile

    @ViewBuilder
    private func row(_ s: [String: Any]) -> some View {
        let id = serverId(from: s)
        let ready = (s["ready"] as? Bool) ?? false
        let suspended = (s["suspended"] as? Bool) == true

        // Fallback exakt wie Flutter: suspended / unknown / installing.
        let fallbackKey = suspended ? "suspended" : ready ? "unknown" : "installing"
        let pill: (label: String, color: Color) = {
            if let id, let st = rowStates[id] { return st }
            return (serverStateLabel(fallbackKey), serverStateColor(fallbackKey))
        }()

        Button {
            if let id {
                router.openServer(id)
            }
        } label: {
            CardBox(padding: EdgeInsets(top: 14, leading: 16,
                                       bottom: 14, trailing: 16)) {
                HStack(spacing: 12) {
                    Image(systemName: "server.rack")
                        .foregroundStyle(Color.primary)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(s["name"] as? String ?? "")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary)
                        let meta = serverMeta(s)
                        if !meta.isEmpty {
                            Text(meta)
                                .font(.caption)
                                .foregroundStyle(Brand.muted)
                        }
                        StatePill(label: pill.label, color: pill.color)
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

    // MARK: - Daten

    private func load() async {
        do {
            let res = try await session.api.get("/servers")
            data = res.data as? [String: Any]
            err = nil
            await refreshStatuses()
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }

    /// `_refreshStatuses`: nur ready & nicht pausierte Server, Key `state`,
    /// Fehler → „Keine Verbindung“ / „Nicht erreichbar“.
    private func refreshStatuses() async {
        guard let data else { return }
        var list = (data["servers"] as? [[String: Any]] ?? [])
        list += (data["shared"] as? [[String: Any]] ?? [])
        await withTaskGroup(of: (Int, (String, Color))?.self) { group in
            for s in list {
                guard let id = serverId(from: s) else { continue }
                if (s["ready"] as? Bool) != true { continue }
                if (s["suspended"] as? Bool) == true { continue }
                group.addTask { @MainActor in
                    do {
                        let st = try await session.api.get("/servers/\(id)/status")
                        let state = (st.data["state"] as? String) ?? "unknown"
                        return (id, (serverStateLabel(state),
                                     serverStateColor(state)))
                    } catch let e as ApiError {
                        return (id, (e.offline ? "Keine Verbindung" : "Nicht erreichbar",
                                     Brand.error))
                    } catch {
                        return (id, ("Keine Verbindung", Brand.error))
                    }
                }
            }
            var map: [Int: (label: String, color: Color)] = [:]
            for await item in group {
                if let item { map[item.0] = item.1 }
            }
            rowStates = map
        }
    }
}
