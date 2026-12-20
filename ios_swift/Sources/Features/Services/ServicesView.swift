import SwiftUI

/// `GET /servers` – eingerichtete, gemeinsame und ausstehende Server,
/// „Jetzt bestellen“ → Shop. Entspricht `ServicesScreen` der Flutter-App.
struct ServicesView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var data: [String: Any]?
    @State private var err: String?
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
                        if let shared = data["shared"] as? [[String: Any]], !shared.isEmpty {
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
                        if let pending = data["pending"] as? [[String: Any]], !pending.isEmpty {
                            SectionTitle("Einrichtung")
                            ForEach(Array(pending.enumerated()), id: \.offset) { _, p in
                                CardBox {
                                    HStack(spacing: 12) {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(p["name"] as? String ?? "Dein Server")
                                                .font(.subheadline.weight(.semibold))
                                            if p["failed"] as? Bool == true {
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
        default:
            EmptyView()
        }
    }

    // MARK: - Zeile

    @ViewBuilder
    private func row(_ s: [String: Any]) -> some View {
        let id = (s["id"] as? Int) ?? -1
        let state = (s["state"] as? String) ?? (s["status"] as? String) ?? "unknown"
        let shared = (s["shared"] as? Bool) ?? false

        Button {
            if s["pending"] as? Bool != true {
                AppRouter.shared.openServer(id)
            }
        } label: {
            CardBox {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(s["name"] as? String ?? "")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary)
                        if !serverMeta(s).isEmpty {
                            Text(serverMeta(s))
                                .font(.caption)
                                .foregroundStyle(Brand.muted)
                        }
                        if !shared {
                            StatePill(state: state)
                        } else {
                            Text("Geteilt von \(s["owner_name"] as? String ?? "—")")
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

    private func load() async {
        do {
            let res = try await session.api.get("/servers")
            data = res.data as? [String: Any]
            err = nil
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }
}
