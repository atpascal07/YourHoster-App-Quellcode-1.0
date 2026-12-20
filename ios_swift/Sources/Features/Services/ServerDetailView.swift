import SwiftUI
import UIKit

/// `GET /servers/{id}` – Steuerung, Status, Adresse, Ressourcen-Meter,
/// Verlauf (3 Charts), „Verwalten“-Menü und Gefahren-Zeile.
/// 1:1 nach `ServerScreen` der Flutter-App (Key `state` aus `/status`).
struct ServerDetailView: View {
    let serverId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var server: [String: Any]?
    @State private var can: [String: Any] = [:]
    @State private var err: String?
    @State private var status: [String: Any]?
    @State private var history: [String: Any]?
    @State private var hHours = 6
    @State private var tools: [String: Any]?
    @State private var busy = false
    @State private var timer: Timer?
    @State private var name = ""

    init(serverId: String) {
        self.serverId = serverId
    }

    private var s: [String: Any] { server ?? [:] }
    private var st: [String: Any] { status ?? [:] }

    /// `stateKey` wie in Flutter: state aus /status, sonst Fallback-Logik.
    private var stateKey: String {
        if let v = st["state"] as? String, !v.isEmpty { return v }
        if (s["suspended"] as? Bool) == true { return "suspended" }
        if (s["ready"] as? Bool) != true { return "installing" }
        return "unknown"
    }

    private var running: Bool {
        stateKey == "running" || stateKey == "starting"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let err, server == nil {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 380)
                } else if server != nil {
                    // Name + Status + Spiel/Standort
                    Text((s["name"] as? String) ?? name)
                        .font(.system(size: 28, weight: .heavy))
                        .padding(.top, 2)
                    HStack(spacing: 8) {
                        StatePill(state: stateKey)
                        let loc = [
                            (s["game"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                            (s["location"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                        ].compactMap { $0 }.joined(separator: " · ")
                        if !loc.isEmpty {
                            Text(loc)
                                .font(.caption)
                                .foregroundStyle(Brand.muted)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .padding(.top, 6)

                    powerBar
                        .padding(.top, 14)

                    addressCard

                    metersCard

                    playersCard

                    historySection

                    SectionTitle("Verwalten")
                    CardBox(padding: EdgeInsets()) {
                        VStack(alignment: .leading, spacing: 0) {
                            manageRows
                        }
                    }

                    SectionTitle("")
                    CardBox(padding: EdgeInsets()) {
                        VStack(alignment: .leading, spacing: 0) {
                            if (s["owner"] as? Bool) == true {
                                NavRow(icon: "arrow.clockwise.circle",
                                       title: "Neu installieren",
                                       subtitle: "Spieldateien werden ersetzt",
                                       danger: true) {
                                    Task { await reinstall() }
                                }
                            } else {
                                NavRow(icon: "rectangle.portrait.and.arrow.right",
                                       title: "Server verlassen",
                                       subtitle: "Gehört \(s["owner_name"] as? String ?? "")",
                                       danger: true) {
                                    Task { await leave() }
                                }
                            }
                        }
                    }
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

    // MARK: - Power-Bar

    private var powerBar: some View {
        Group {
            if (can["power"] as? Bool) == true {
                HStack(spacing: 8) {
                    Button {
                        Task { await power(signal: "start") }
                    } label: {
                        Label("Start", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .disabled(busy || running)

                    Button {
                        Task { await power(signal: "restart") }
                    } label: {
                        Label("Neustart", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.bordered)
                    .disabled(busy)

                    Button {
                        Task { await power(signal: "stop") }
                    } label: {
                        Label("Stopp", systemImage: "power")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.bordered)
                    .tint(Brand.error)
                    .disabled(busy || !running)
                }
            }
        }
    }

    // MARK: - Serveradresse

    @ViewBuilder
    private var addressCard: some View {
        let addr = (st["address"] as? String) ?? ""
        if !addr.isEmpty {
            CardBox {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Serveradresse")
                        .font(.caption2)
                        .foregroundStyle(Brand.muted)
                        .tracking(0.3)
                    HStack {
                        Text(addr)
                            .font(.system(.body, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = addr
                            ToastCenter.shared.show("Kopiert")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .imageScale(.medium)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("Spieler geben diese Adresse im Spiel ein.")
                        .font(.caption2)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(.top, 14)
        }
    }

    // MARK: - Ressourcen (aus /status)

    @ViewBuilder
    private var metersCard: some View {
        let cpu = st["cpu"] as? [String: Any]
        let mem = st["memory"] as? [String: Any]
        let disk = st["disk"] as? [String: Any]
        let net = st["net"] as? [String: Any]
        if cpu != nil && mem != nil && disk != nil {
            CardBox {
                VStack(alignment: .leading, spacing: 12) {
                    // CPU
                    if let cpu {
                        let used = (cpu["used"] as? NSNumber)?.doubleValue ?? 0
                        let limit = (cpu["limit"] as? NSNumber)?.doubleValue
                        meter("CPU", icon: "cpu",
                              value: "\(statusNum(used)) %",
                              sub: limit.map {
                                  "von \(statusNum($0 / 100)) vCores"
                              } ?? "ohne Limit",
                              pct: limit.flatMap { $0 > 0 ? used / $0 * 100 : nil })
                    }
                    // RAM
                    if let mem {
                        let used = (mem["used"] as? NSNumber)?.doubleValue ?? 0
                        let limit = (mem["limit"] as? NSNumber)?.doubleValue
                        meter("RAM", icon: "memorychip",
                              value: formatBytes(used),
                              sub: limit.map { "von \(formatBytes($0))" },
                              pct: limit.flatMap { $0 > 0 ? used / $0 * 100 : nil })
                    }
                    // Speicher
                    if let disk {
                        let used = (disk["used"] as? NSNumber)?.doubleValue ?? 0
                        let limit = (disk["limit"] as? NSNumber)?.doubleValue
                        meter("Speicher", icon: "internaldrive",
                              value: formatBytes(used),
                              sub: limit.map { "von \(formatBytes($0))" },
                              pct: limit.flatMap { $0 > 0 ? used / $0 * 100 : nil })
                    }
                    // Laufzeit
                    let uptime = stateKey == "running"
                        ? formatUptime((st["uptime"] as? NSNumber)?.doubleValue ?? 0)
                        : "–"
                    let netSub: String? = net.map {
                        "↓ \(formatBytes(($0["rx"] as? NSNumber)?.doubleValue ?? 0))"
                            + "  ↑ \(formatBytes(($0["tx"] as? NSNumber)?.doubleValue ?? 0))"
                    }
                    meter("Laufzeit", icon: "clock", value: uptime,
                          sub: netSub, pct: nil)
                }
            }
            .padding(.top, 14)
        }
    }

    private func meter(_ label: String, icon: String, value: String,
                       sub: String?, pct: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: icon)
                    .imageScale(.small)
                    .foregroundStyle(Brand.muted)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Brand.muted)
                Spacer()
                Text(value)
                    .font(.subheadline.weight(.bold))
            }
            if let sub {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(Brand.muted)
                    .padding(.leading, 21)
            }
            if let pct {
                ProgressView(value: min(max(pct, 0) / 100, 1))
                    .tint(pct > 85 ? Brand.warning : Brand.accent)
            }
        }
    }

    // MARK: - Spieler online

    @ViewBuilder
    private var playersCard: some View {
        if let players = st["players"] as? [String: Any] {
            CardBox {
                VStack(spacing: 4) {
                    Text("Spieler online")
                        .font(.caption2)
                        .foregroundStyle(Brand.muted)
                    Text("\(players["online"] ?? 0) / \(players["max"] ?? 0)")
                        .font(.system(size: 26, weight: .heavy))
                    if let names = players["names"] as? [String], !names.isEmpty {
                        Text(names.joined(separator: ", "))
                            .font(.caption2)
                            .foregroundStyle(Brand.muted)
                            .multilineTextAlignment(.center)
                    }
                    if let motd = players["motd"] as? String, !motd.isEmpty {
                        Text(motd)
                            .font(.caption2)
                            .foregroundStyle(Brand.muted)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 6)
        }
    }

    // MARK: - Verlauf (3 Charts wie Flutter)

    private var historySection: some View {
        let points = (history?["points"] as? [[String: Any]] ?? [])
        let cpuLimit = (history?["cpu_limit"] as? NSNumber)?.doubleValue
        let memLimit = (history?["memory_limit"] as? NSNumber)?.doubleValue

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Verlauf")
                    .font(.headline)
                Spacer()
                ForEach([6, 24, 48], id: \.self) { h in
                    Button("\(h) h") {
                        hHours = h
                        Task { await loadHistory() }
                    }
                    .font(hHours == h ? .caption.weight(.bold) : .caption)
                    .foregroundStyle(hHours == h ? Brand.accent : Brand.muted)
                    .padding(.horizontal, 6)
                }
            }
            .padding(.top, 16)
            .padding(.bottom, 8)

            CardBox {
                if points.count < 2 {
                    Text("Der Verlauf füllt sich in den nächsten Minuten.")
                        .font(.caption)
                        .foregroundStyle(Brand.muted)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        histLine("CPU", color: Brand.accent, points: points,
                                 key: "cpu", limit: cpuLimit,
                                 fmt: { "\(deNum($0)) %" })
                        histLine("RAM", color: Brand.success, points: points,
                                 key: "mem", limit: memLimit, fmt: { mbLabel($0) })
                        histLine("Spieler", color: Brand.warning, points: points,
                                 key: "players", limit: nil, fmt: { deNum($0) })
                    }
                }
            }
        }
    }

    private func histLine(_ label: String, color: Color,
                          points: [[String: Any]], key: String,
                          limit: Double?, fmt: (Double) -> String) -> some View {
        let pts: [(t: Double, v: Double)] = points.compactMap { p in
            guard let t = (p["t"] as? NSNumber)?.doubleValue,
                  let v = (p[key] as? NSNumber)?.doubleValue else { return nil }
            return (t, v)
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.caption.weight(.bold))
                Spacer()
                if let last = pts.last {
                    let peak = pts.map(\.v).max() ?? last.v
                    Text("\(fmt(last.v)) · Spitze \(fmt(peak))")
                        .font(.caption2)
                        .foregroundStyle(Brand.muted)
                }
            }
            if pts.count >= 2 {
                HistSparkline(pts: pts, color: color, maxVal: limit)
                    .frame(height: 64)
            }
        }
    }

    // MARK: - Verwalten (Menü wie `_manageRows`)

    @ViewBuilder
    private var manageRows: some View {
        let tcan = tools?["can"] as? [String: Any] ?? [:]
        let mc = (tools?["minecraft"] as? Bool) ?? false
        let games = (tools?["games"] as? Bool) ?? false
        let modsRaw = tools?["mods"]
        let modsShown = modsRaw != nil && !((modsRaw as? Bool) == false)
        let owner = (s["owner"] as? Bool) == true
        let panelUrl = (s["panel_url"] as? String) ?? ""

        if (can["power"] as? Bool) == true {
            NavRowLink(icon: "terminal",
                       title: "Live-Konsole",
                       subtitle: "Ausgabe live sehen, Befehle senden",
                       value: Route.console(serverId))
        }
        if tools != nil {
            if mc {
                NavRowLink(icon: "person", title: "Spieler",
                           subtitle: "Whitelist, OP, Kick, Ban",
                           value: Route.sub(.players, serverId: serverId))
            }
            if (tcan["settings"] as? Bool) == true {
                NavRowLink(icon: "calendar", title: "Zeitpläne",
                           subtitle: "Auto-Neustart, Auto-Backup",
                           value: Route.sub(.schedules, serverId: serverId))
            }
            if mc && (tcan["settings"] as? Bool) == true {
                NavRowLink(icon: "slider.horizontal.3",
                           title: "Minecraft-Einstellungen",
                           subtitle: "Schwierigkeit, PvP, Spielmodus, MOTD …",
                           value: Route.sub(.props, serverId: serverId))
            }
            if (tcan["owner"] as? Bool) == true {
                NavRowLink(icon: "globe", title: "Version & Spiel",
                           subtitle: games ? "Version wechseln, anderes Spiel"
                                           : "Version wechseln",
                           value: Route.sub(.version, serverId: serverId))
            }
            if modsShown && (tcan["settings"] as? Bool) == true {
                NavRowLink(icon: "puzzlepiece.extension",
                           title: (modsRaw as? String) == "plugin"
                                  ? "Plugins" : "Mods & Modpacks",
                           subtitle: "Suchen und mit einem Tipp installieren",
                           value: Route.sub(.mods, serverId: serverId))
            }
            if (tcan["owner"] as? Bool) == true {
                NavRowLink(icon: "safari", title: "Öffentliche Seite",
                           subtitle: "Serverseite, Serverliste, Status-Widget",
                           value: Route.sub(.page, serverId: serverId))
            }
            if mc && (tcan["owner"] as? Bool) == true {
                NavRow(icon: "globe", title: "Neue Welt",
                       subtitle: "Welt zurücksetzen, optional mit Seed") {
                    Task { await newWorld() }
                }
            }
        }
        if (can["backups"] as? Bool) == true {
            NavRowLink(icon: "archivebox", title: "Backups",
                       subtitle: "bis zu \(s["backups_limit"] ?? "")",
                       value: Route.sub(.backups, serverId: serverId))
        }
        if (can["databases"] as? Bool) == true {
            NavRowLink(icon: "cylinder.split.1x2", title: "Datenbanken",
                       subtitle: "bis zu \(s["databases_limit"] ?? "")",
                       value: Route.sub(.databases, serverId: serverId))
        }
        if !panelUrl.isEmpty && (can["panel"] as? Bool) == true {
            NavRow(icon: "terminal", title: "Dateien & Live-Konsole",
                   subtitle: "im Game-Panel") {
                if let u = URL(string: panelUrl) {
                    UIApplication.shared.open(u)
                }
            }
        }
        if (can["settings"] as? Bool) == true {
            NavRowLink(icon: "gearshape", title: "Startparameter",
                       subtitle: "Version, Einstellungen des Spiels",
                       value: Route.sub(.startup, serverId: serverId))
            NavRow(icon: "pencil", title: "Umbenennen") {
                Task { await rename() }
            }
        }
        if owner {
            NavRowLink(icon: "person.2", title: "Mitglieder",
                       subtitle: "Freunde einladen und Rechte festlegen",
                       value: Route.sub(.members, serverId: serverId))
        }
        NavRowLink(icon: "headphones", title: "Hilfe zu diesem Server",
                   value: Route.ticketNew(serverId: serverId))
    }

    // MARK: - Daten & Aktionen

    private func load() async {
        do {
            let res = try await session.api.get("/servers/\(serverId)")
            server = res.data as? [String: Any]
            can = (server?["can"] as? [String: Any]) ?? [:]
            err = nil
            if let n = server?["name"] as? String {
                name = n
                router.rememberName(n, sid: serverId)
            }
            await refreshStatus()
            await loadHistory()
            await loadTools()
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
    }

    /// `GET /status` – Key `state`; 423 → suspended, sonst offline.
    private func refreshStatus() async {
        guard server != nil else { return }
        do {
            let res = try await session.api.get("/servers/\(serverId)/status")
            status = res.data as? [String: Any]
        } catch let e as ApiError {
            if e.status == 423 {
                status = ["state": "suspended"]
            } else if (status?["state"] as? String) == nil {
                status = ["state": "offline"]
            }
        } catch {
            if (status?["state"] as? String) == nil {
                status = ["state": "offline"]
            }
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
            history = res.data as? [String: Any]
        } catch {
            history = nil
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
        if signal == "stop" {
            let ok = await formAsk(
                title: "Server wirklich stoppen?",
                fields: [],
                button: "Stoppen",
                submit: { _ in
                    await self.doPower(signal: signal)
                    return nil
                }
            )
            _ = ok
            return
        }
        await doPower(signal: signal)
    }

    private func doPower(signal: String) async -> String? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.api.post("/servers/\(serverId)/power",
                                           body: ["signal": signal])
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            let msg: String
            switch signal {
            case "start": msg = "Wird gestartet …"
            case "restart": msg = "Wird neu gestartet …"
            default: msg = "Wird gestoppt …"
            }
            ToastCenter.shared.show(msg)
            await refreshStatus()
            return nil
        } catch let e as ApiError {
            return e.message
        } catch {
            return "Etwas ist schiefgelaufen."
        }
    }

    private func rename() async {
        let current = (server?["name"] as? String) ?? ""
        guard let vals = await formAsk(
            title: "Server umbenennen",
            fields: [AskField(name: "name", label: "Name", value: current)],
            button: "Speichern",
            submit: { v in
                do {
                    _ = try await self.session.api
                        .put("/servers/\(self.serverId)/name",
                             body: ["name": v["name"] ?? ""])
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    return nil
                } catch let e as ApiError {
                    return e.message
                } catch {
                    return "Etwas ist schiefgelaufen."
                }
            }
        ) else { return }
        _ = vals
        await load()
    }

    private func reinstall() async {
        let current = (server?["name"] as? String) ?? ""
        _ = await formAsk(
            title: "„\(current)“ neu installieren?",
            text: "Die Spieldateien werden ersetzt, eigene Dateien und Welten können verloren gehen. Mach vorher ein Backup.",
            fields: [AskField(name: "current_password", label: "Dein Passwort",
                              type: "password")],
            button: "Neu installieren",
            danger: true,
            submit: { v in
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/reinstall",
                              body: ["current_password": v["current_password"] ?? ""])
                    return nil
                } catch let e as ApiError {
                    return e.message
                } catch {
                    return "Etwas ist schiefgelaufen."
                }
            }
        )
        await load()
    }

    private func leave() async {
        guard await formAsk(
            title: "Server verlassen?",
            text: "Du hast danach keinen Zugriff mehr, bis du wieder eingeladen wirst.",
            fields: [],
            button: "Verlassen",
            danger: true,
            submit: { _ in
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/leave", body: [:])
                    return nil
                } catch let e as ApiError {
                    return e.message
                } catch {
                    return "Etwas ist schiefgelaufen."
                }
            }
        ) != nil else { return }
        router.go(.services)
    }

    private func newWorld() async {
        _ = await formAsk(
            title: "Neue Welt erstellen?",
            text: "Die aktuelle Welt (Overworld, Nether, End) wird gelöscht. Vorher wird ein Backup gemacht, wenn dein Paket Backups hat.",
            fields: [
                AskField(name: "seed", label: "Seed (leer = zufällig)"),
                AskField(name: "current_password", label: "Dein Passwort",
                         type: "password")
            ],
            button: "Neue Welt",
            danger: true,
            submit: { v in
                var body: [String: Any] = [
                    "current_password": v["current_password"] ?? "",
                    "backup": true
                ]
                let seed = v["seed"] ?? ""
                body["seed"] = seed.isEmpty ? NSNull() : seed
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/world-reset",
                              body: body)
                    return nil
                } catch let e as ApiError {
                    return e.message
                } catch {
                    return "Etwas ist schiefgelaufen."
                }
            }
        )
        await load()
    }
}

// ── Flächenlinien-Chart wie `_LineChartPainter` ─────────────────────────────

private struct HistSparkline: View {
    let pts: [(t: Double, v: Double)]
    let color: Color
    let maxVal: Double?

    var body: some View {
        Canvas { context, size in
            let t0 = pts.first?.t ?? 0
            let t1 = (pts.last?.t ?? 0) > t0 ? (pts.last?.t ?? 0) : t0 + 1
            var top = maxVal ?? 0
            for p in pts where p.v > top { top = p.v }
            let topSafe = top <= 0 ? 1.0 : top

            func xy(_ p: (t: Double, v: Double)) -> CGPoint {
                CGPoint(x: (p.t - t0) / (t1 - t0) * Double(size.width),
                        y: Double(size.height) - 3
                            - p.v / topSafe * (Double(size.height) - 6))
            }

            guard let first = pts.first else { return }
            var line = Path()
            line.move(to: xy(first))
            for p in pts.dropFirst() { line.addLine(to: xy(p)) }

            var area = line
            area.addLine(to: CGPoint(x: Double(size.width), y: Double(size.height)))
            area.addLine(to: CGPoint(x: 0, y: Double(size.height)))
            area.closeSubpath()

            context.fill(area, with: .color(color.opacity(0.15)))
            context.stroke(line, with: .color(color),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round,
                                              lineJoin: .round))
        }
    }
}
