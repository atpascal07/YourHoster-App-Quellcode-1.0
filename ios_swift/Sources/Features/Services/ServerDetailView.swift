import SwiftUI
import UIKit

/// `GET /servers/{id}` – Steuerung, Status, Verlauf, Minecraft-Abschnitt,
/// Menü-Navigation, Rename/Reinstall/Leave/World-Reset.
/// 1:1 nach `ServerScreen` der Flutter-App.
struct ServerDetailView: View {
    let serverId: Int
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var server: [String: Any]?
    @State private var can: [String: Any] = [:]
    @State private var err: String?
    @State private var status: [String: Any]?
    @State private var state = "unknown"
    @State private var history: [[String: Any]]?
    @State private var hHours = 6
    @State private var tools: [String: Any]?
    @State private var busy = false
    @State private var timer: Timer?
    @State private var name: String

    init(serverId: Int) {
        self.serverId = serverId
        self._name = State(initialValue: "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let err {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 380)
                } else if let server {
                    let nameStr = (server["name"] as? String) ?? name

                    Text(nameStr)
                        .font(.largeTitle.weight(.bold))
                        .padding(.top, 2)

                    statusRow

                    controlCard

                    if let usage = serverUsage {
                        usageCard(usage)
                    }

                    historyCard

                    if let tools, (tools["minecraft"] as? Bool) == true {
                        minecraftSection
                    }

                    menuSection
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: 380)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .refreshable { await load() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if server == nil { Task { await load() } }
            startPolling()
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    // MARK: - Statuszeile

    private var statusRow: some View {
        let uptime = server.map { server -> Double? in
            guard let r = (server["resource_usage"] as? [String: Any])?["ram"] as? [String: Any],
                  let st = r["start_time"] as? String else { return nil }
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "de_AT")
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
            guard let start = fmt.date(from: st) else { return nil }
            return Date().timeIntervalSince(start)
        } ?? nil

        let s = server ?? [:]
        let online = status.map { ($0["online"] as? Bool) ?? false } ?? false
        let hasStarted = (s["has_started"] as? Bool) ?? false
        let suspended = (s["suspended"] as? Bool) ?? false

        let label: String
        let color: Color
        if suspended {
            label = "Pausiert"; color = serverStateColor("suspended")
        } else if state == "unknown" {
            label = "…"; color = Brand.muted
        } else if online || state == "running" || state == "starting" || state == "stopping" {
            label = serverStateLabel(state); color = serverStateColor(state)
        } else if !hasStarted {
            label = "Wird installiert …"; color = Brand.info
        } else {
            label = "Offline"; color = serverStateColor("offline")
        }

        return CardBox {
            HStack(spacing: 10) {
                StatePill(label: label, color: color)
                Spacer()
                if let uptime {
                    Text(formatUptime(uptime))
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                }
            }
        }
    }

    // MARK: - Steuerung

    private var controlCard: some View {
        let s = server ?? [:]
        let online = status.map { ($0["online"] as? Bool) ?? false } ?? false
        let suspended = (s["suspended"] as? Bool) ?? false
        let running = online || ["running", "starting", "stopping"].contains(state)
        let canPower = (can["power"] as? Bool) ?? false

        let actionTitle: String
        if !running { actionTitle = "Starten" }
        else if state == "stopping" || !online { actionTitle = "Stoppen" }
        else { actionTitle = "Neustarten" }

        return CardBox {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Button {
                        Task { await power(signal: running ? "restart" : "start") }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: running
                                  ? "arrow.counterclockwise" : "play.fill")
                                .font(.title3)
                            Text(actionTitle)
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .disabled(busy || !canPower || suspended)

                    Button {
                        Task { await power(signal: "stop") }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.title3)
                            Text("Stoppen")
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                    .disabled(busy || !running || !canPower || suspended)
                }
                if suspended {
                    Text("Server pausiert? Kontaktiere den Support.")
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                }
            }
        }
    }

    // MARK: - Ressourcen

    private var serverUsage: [String: Any]? {
        (server?["resource_usage"] as? [String: Any])
    }

    private func usageCard(_ u: [String: Any]) -> some View {
        let ram = u["ram"] as? [String: Any]
        let disk = u["disk"] as? [String: Any]
        let cpu = (u["cpu"] as? [String: Any])?["percent"] as? Double
        let ramPct = (ram?["percent"] as? Double)
        let diskPct = (disk?["percent"] as? Double)

        return CardBox {
            VStack(alignment: .leading, spacing: 12) {
                usageRow(title: "CPU", pct: cpu, current: cpu)
                usageRow(title: "RAM", pct: ramPct,
                         current: ram.map { ($0["used"] as? Double).map(formatBytes) } ?? nil,
                         total: ram.map { ($0["total"] as? Double).map(formatBytes) } ?? nil)
                usageRow(title: "Speicherplatz", pct: diskPct,
                         current: disk.map { ($0["used"] as? Double).map(formatBytes) } ?? nil,
                         total: disk.map { ($0["total"] as? Double).map(formatBytes) } ?? nil)
            }
        }
    }

    @ViewBuilder
    private func usageRow(title: String, pct: Double?, current: String? = nil,
                          total: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.caption).foregroundStyle(Brand.muted)
                Spacer()
                if let current {
                    Text(current + (total.map { " / \($0)" } ?? ""))
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                }
                if let pct {
                    Text(statusNum(pct) + " %")
                        .font(.caption.weight(.semibold))
                }
            }
            ProgressView(value: min((pct ?? 0) / 100, 1))
                .tint((pct ?? 0) >= 90 ? Brand.error : Brand.accent)
        }
    }

    // MARK: - Verlauf (Chart)

    private var historyCard: some View {
        let pts = (history ?? []).compactMap { p -> (t: Double, cpu: Double, mem: Double)? in
            guard let d = p["t"] as? Double,
                  let c = p["cpu"] as? Double,
                  let m = p["mem"] as? Double else { return nil }
            return (d, c, m)
        }
        let cpuLimit = history?.first?["cpu_limit"] as? Double ?? 0
        let memLimit = history?.first?["memory_limit"] as? Double ?? 0

        return CardBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Verlauf")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Menu {
                        ForEach([6, 24, 48], id: \.self) { h in
                            Button("\(h) Std") { hHours = h; Task { await loadHistory() } }
                        }
                    } label: {
                        Text("\(hHours) Std")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Brand.accent.opacity(0.15), in: Capsule())
                            .foregroundStyle(Brand.accent)
                    }
                }
                if history == nil {
                    Text("Verlauf wird geladen …")
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                } else if pts.isEmpty {
                    Text("Der Verlauf füllt sich – schau später nochmal vorbei.")
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                } else {
                    ChartLegend(pts: pts, cpuLimit: cpuLimit, memLimit: memLimit)
                        .frame(height: 110)
                    HStack {
                        legendDot(Brand.accent, "CPU")
                        legendDot(Brand.info, "RAM")
                        legendDot(Brand.muted, "Zeit")
                    }
                }
            }
        }
    }

    private func legendDot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(t).font(.caption2).foregroundStyle(Brand.muted)
        }
    }

    // MARK: - Minecraft

    private var minecraftSection: some View {
        let mc = tools?["minecraft"] as? Bool ?? false
        let mcTools = tools?["minecraft_tools"] as? [String: Any] ?? [:]
        let canSettings = mcTools["can"] as? [String: Any] ?? [:]
        let canOwner = (mcTools["can_owner"] as? Bool) ?? false

        return Group {
            if mc {
                SectionTitle("Minecraft")
                CardBox {
                    VStack(alignment: .leading, spacing: 10) {
                        if canSettings["settings"] as? Bool == true {
                            NavRowLink(icon: "slider.horizontal.3",
                                       title: "Einstellungen",
                                       value: Route.sub(.props, serverId: serverId))
                        }
                        if canOwner {
                            NavRowLink(icon: "clock.arrow.circlepath",
                                       title: "Zeitpläne",
                                       value: Route.sub(.schedules, serverId: serverId))
                        }
                        if mcTools["mods"] as? Bool == true {
                            NavRowLink(icon: "puzzlepiece.extension",
                                       title: "Mods & Plugins",
                                       value: Route.sub(.mods, serverId: serverId))
                        }
                        if mcTools["games"] as? Bool == true {
                            NavRowLink(icon: "gamecontroller",
                                       title: "Spielversionen",
                                       value: Route.sub(.version, serverId: serverId))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Menü

    private var menuSection: some View {
        let canReadFiles = (can["read_files"] as? Bool) ?? false

        return Group {
            SectionTitle("Server")
            CardBox {
                VStack(alignment: .leading, spacing: 0) {
                    if (can["open_console"] as? Bool) == true {
                        NavRowLink(icon: "terminal", title: "Konsole",
                                   value: Route.console(serverId))
                    }
                    if canReadFiles {
                        NavRowLink(icon: "folder", title: "Dateien",
                                   value: Route.sub(.backups, serverId: serverId))
                    }
                    if (can["db"] as? Bool) == true {
                        NavRowLink(icon: "cylinder.split.1x2", title: "Datenbanken",
                                   value: Route.sub(.databases, serverId: serverId))
                    }
                    if canReadFiles {
                        NavRowLink(icon: "gearshape", title: "Startparameter",
                                   value: Route.sub(.startup, serverId: serverId))
                    }
                    if (can["members"] as? Bool) == true {
                        NavRowLink(icon: "person.2", title: "Mitglieder",
                                   value: Route.sub(.members, serverId: serverId))
                    }
                    if (can["world_reset"] as? Bool) == true {
                        NavRow(icon: "globe", title: "Neue Welt erstellen",
                               subtitle: "Welt, Inventar und Spielerdaten werden zurückgesetzt",
                               danger: true) {
                            Task { await newWorld() }
                        }
                    }
                }
            }

            SectionTitle("")
            CardBox {
                VStack(alignment: .leading, spacing: 0) {
                    if (can["page"] as? Bool) == true {
                        NavRowLink(icon: "safari", title: "Öffentliche Seite",
                                   value: Route.sub(.page, serverId: serverId))
                    }
                    if (can["rename"] as? Bool) == true {
                        NavRow(icon: "pencil", title: "Umbenennen") {
                            Task { await rename() }
                        }
                    }
                    if (can["reinstall"] as? Bool) == true {
                        NavRow(icon: "arrow.clockwise.icircle",
                               title: "Server neu installieren") {
                            Task { await reinstall() }
                        }
                    }
                    if (can["leave"] as? Bool) == true {
                        NavRow(icon: "rectangle.portrait.and.arrow.right",
                               title: "Server verlassen", danger: true) {
                            Task { await leave() }
                        }
                    }
                    NavRow(icon: "creditcard", title: "Vertrag") {
                        router.go(.billing)
                    }
                    NavRow(icon: "circlebadge.2", title: "Support") {
                        router.go(.support)
                    }
                }
            }
        }
    }

    // MARK: - Daten & Aktionen

    private func load() async {
        do {
            let res = try await session.api.get("/servers/\(serverId)")
            server = res.data as? [String: Any]
            can = (server?["can"] as? [String: Any]) ?? [:]
            err = nil
            if let s = server, let n = s["name"] as? String { name = n }
            await refreshStatus()
            await loadHistory()
            await loadTools()
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }

    private func refreshStatus() async {
        guard server != nil else { return }
        do {
            let res = try await session.api.get("/servers/\(serverId)/status")
            status = res.data as? [String: Any]
            if let st = status?["status"] as? String { state = st }
        } catch {
            status = nil
        }
    }

    private func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            Task { @MainActor in await refreshStatus() }
        }
    }

    private func loadHistory() async {
        do {
            let res = try await session.api
                .get("/servers/\(serverId)/history?hours=\(hHours)")
            history = res.data as? [[String: Any]]
        } catch {
            history = []
        }
    }

    private func loadTools() async {
        do {
            let res = try await session.api.get("/servers/\(serverId)/tools")
            tools = res.data as? [String: Any]
        } catch {
            tools = nil
        }
    }

    private func power(signal: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.api.post("/servers/\(serverId)/power",
                                           body: ["signal": signal])
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            await refreshStatus()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func rename() async {
        let current = (server?["name"] as? String) ?? ""
        guard let vals = await formAsk(
            title: "Server umbenennen",
            fields: [AskField(name: "name", label: "Servername", value: current)],
            button: "Speichern"
        ) else { return }
        do {
            _ = try await session.api.put("/servers/\(serverId)/name",
                                          body: ["name": vals["name"] ?? ""])
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func reinstall() async {
        guard await confirmAsk(title: "Server wirklich neu installieren?",
                               okLabel: "Neu installieren") else { return }
        do {
            _ = try await session.api
                .post("/servers/\(serverId)/reinstall", body: [:])
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func leave() async {
        guard await confirmAsk(title: "Server wirklich verlassen?",
                               okLabel: "Verlassen") else { return }
        do {
            _ = try await session.api.post("/servers/\(serverId)/leave", body: [:])
            router.go(.services)
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func newWorld() async {
        let fields = [
            AskField(name: "seed", label: "Seed (leer = Zufall)"),
            AskField(name: "current_password", label: "Passwort", type: "password")
        ]
        guard let vals = await formAsk(
            title: "Neue Welt erstellen",
            text: "Welt, Inventar und Spielerdaten werden auf diesem Server zurückgesetzt. Der Vorgang kann nicht rückgängig gemacht werden.",
            fields: fields,
            button: "Zurücksetzen",
            danger: true
        ) else { return }
        do {
            _ = try await session.api.post("/servers/\(serverId)/world-reset", body: [
                "seed": vals["seed"] ?? "",
                "current_password": vals["current_password"] ?? "",
                "backup": true
            ])
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Verlaufs-Chart (CPU + RAM über die Zeit) ────────────────────────────────

private struct ChartLegend: View {
    let pts: [(t: Double, cpu: Double, mem: Double)]
    let cpuLimit: Double
    let memLimit: Double

    var body: some View {
        Canvas { context, size in
            guard let minT = pts.map({ $0.t }).min(),
                  let maxT = pts.map({ $0.t }).max(),
                  maxT > minT else { return }
            let maxV = max(pts.map({ $0.cpu }).max() ?? 1,
                           pts.map({ $0.mem }).max() ?? 1, 1) * 1.15

            func point(_ p: (t: Double, cpu: Double), y: Bool) -> CGPoint {
                let x = (p.t - minT) / (maxT - minT) * Double(size.width)
                let v = y ? p.mem : p.cpu
                let yy = Double(size.height) - (v / maxV) * Double(size.height)
                return CGPoint(x: x, y: yy)
            }

            // RAM-Flächen
            var memPath = Path()
            let memPts = pts.map { (t: $0.t, cpu: $0.mem) }
            if let first = memPts.first {
                memPath.move(to: CGPoint(x: 0, y: Double(size.height)))
                memPath.addLine(to: point(first, y: true))
                for p in memPts.dropFirst() { memPath.addLine(to: point(p, y: true)) }
                memPath.addLine(to: CGPoint(x: Double(size.width), y: Double(size.height)))
                memPath.closeSubpath()
                context.fill(memPath, with: .color(Brand.info.opacity(0.18)))
            }

            // RAM-Linie
            var memLine = Path()
            for (i, p) in memPts.enumerated() {
                let pt = point(p, y: true)
                if i == 0 { memLine.move(to: pt) } else { memLine.addLine(to: pt) }
            }
            context.stroke(memLine, with: .color(Brand.info), lineWidth: 2)

            // CPU-Linie
            var cpuLine = Path()
            for (i, p) in pts.enumerated() {
                let pt = point(p, y: false)
                if i == 0 { cpuLine.move(to: pt) } else { cpuLine.addLine(to: pt) }
            }
            context.stroke(cpuLine, with: .color(Brand.accent), lineWidth: 2)

            // Limits (gestrichelt)
            for (limit, color) in [(cpuLimit, Brand.accent), (memLimit, Brand.info)] {
                guard limit > 0, limit <= maxV else { continue }
                let y = Double(size.height) - (limit / maxV) * Double(size.height)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: Double(size.width), y: y))
                context.stroke(line, with: .color(color.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
    }
}
