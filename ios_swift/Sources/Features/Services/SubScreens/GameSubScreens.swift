import SwiftUI

// ── Spieler – GET/POST /servers/{id}/players + /status ──────────────────────

struct PlayersView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var d: [String: Any] = [:]
    @State private var st: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var can: Bool { d["can"] as? Bool ?? false }
    private var players: [String: Any]? {
        st["players"] as? [String: Any]
    }
    private var online: [String] {
        (players?["names"] as? [String]) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Funktioniert, solange der Server läuft.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    if let players {
                        CardBox {
                            VStack(spacing: 2) {
                                Text("Online")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text("\(players["online"] ?? 0) / \(players["max"] ?? 0)")
                                    .font(.system(size: 26, weight: .heavy))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    if can {
                        Button {
                            Task { await manage() }
                        } label: {
                            Label("Spieler verwalten", systemImage: "plus")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Brand.accent)

                        CardBox(padding: EdgeInsets(top: 4, leading: 12,
                                                   bottom: 4, trailing: 12)) {
                            Toggle(isOn: Binding(
                                get: { d["whitelist_on"] as? Bool ?? false },
                                set: { v in
                                    Task {
                                        await act(v ? "whitelist_on"
                                                    : "whitelist_off", nil)
                                    }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Whitelist an")
                                        .font(.system(size: 16))
                                    Text("Nur eingetragene Spieler können joinen")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                            }
                            .tint(Brand.accent)
                        }
                    }

                    if !online.isEmpty {
                        group("Gerade online", names: online,
                              action: "kick", label: "Kicken")
                    }
                    group("Whitelist",
                          names: (d["whitelist"] as? [String]) ?? [],
                          action: "whitelist_remove", label: "Entfernen")
                    group("Operatoren",
                          names: (d["ops"] as? [String]) ?? [],
                          action: "deop", label: "Entfernen")
                    group("Gebannt",
                          names: (d["banned"] as? [String]) ?? [],
                          action: "pardon", label: "Entbannen")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Spieler")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private func group(_ title: String, names: [String],
                       action: String?, label: String) -> some View {
        SectionTitle(title) {
            Text("\(names.count)")
                .font(.system(size: 15))
                .foregroundStyle(Brand.muted)
        }
        CardBox(padding: EdgeInsets()) {
            VStack(spacing: 0) {
                if names.isEmpty {
                    HStack {
                        Text("Niemand")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.muted)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                } else {
                    ForEach(Array(names.enumerated()), id: \.offset) { _, n in
                        HStack(spacing: 14) {
                            Image(systemName: "person")
                                .imageScale(.medium)
                                .foregroundStyle(Brand.text)
                                .frame(width: 24)
                            Text(n)
                                .font(.system(size: 16))
                                .foregroundStyle(Brand.text)
                            Spacer()
                            if can, let action {
                                Button {
                                    Task { await act(action, n) }
                                } label: {
                                    Text(label)
                                        .font(.system(size: 13,
                                                      weight: .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                }
                                .buttonStyle(.bordered)
                                .tint(Brand.cardAlt)
                                .foregroundStyle(Brand.text)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/players")
            d = r.data as? [String: Any] ?? [:]
            st = (try? await session.api
                .get("/servers/\(serverId)/status"))?.data as? [String: Any]
                ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func act(_ action: String, _ name: String?) async {
        do {
            let r = try await session.api.post(
                "/servers/\(serverId)/players",
                body: ["action": action, "name": name ?? NSNull()])
            let msg = (r.data["message"] as? String) ?? "OK"
            ToastCenter.shared.show(msg)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func manage() async {
        guard await formSheet(
            title: "Spieler verwalten",
            fields: [
                SheetField(name: "name", label: "Minecraft-Name"),
                SheetField(name: "action", label: "Aktion", kind: .select,
                           value: "whitelist_add",
                           options: [
                               "whitelist_add": "Auf die Whitelist",
                               "op": "Zum Operator machen",
                               "kick": "Kicken",
                               "ban": "Bannen",
                               "pardon": "Entbannen"
                           ])
            ],
            button: "Ausführen",
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/servers/\(self.serverId)/players",
                        body: ["action": v["action"] ?? "",
                               "name": ((v["name"] as? String) ?? "")
                                .trimmingCharacters(in: .whitespaces)])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await load()
    }
}

// ── Zeitpläne – GET/POST/DELETE /servers/{id}/schedules, toggle ─────────────

struct SchedulesView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?
    @State private var active: [String: Any]?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let err, items.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Was der Server automatisch macht.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    Button {
                        Task { await create() }
                    } label: {
                        Label("Zeitplan hinzufügen", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)

                    if items.isEmpty {
                        EmptyBox(icon: "calendar",
                                 text: "Noch keine Zeitpläne. Ein nächtlicher Neustart hält die meisten Server schnell.")
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(Array(items.enumerated()),
                                        id: \.offset) { _, x in
                                    row(x)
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
        .navigationTitle("Zeitpläne")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
        .confirmationDialog(
            active?["name"] as? String ?? "",
            isPresented: Binding(get: { active != nil },
                                 set: { if !$0 { active = nil } }),
            presenting: active
        ) { x in
            let isActive = x["active"] as? Bool ?? false
            Button(isActive ? "Pausieren" : "Wieder aktivieren") {
                Task { await toggle(x) }
            }
            Button("Löschen", role: .destructive) {
                Task { await remove(x) }
            }
            Button("Abbrechen", role: .cancel) { active = nil }
        } message: { x in
            Text(dialogMessage(x))
        }
    }

    private func dialogMessage(_ x: [String: Any]) -> String {
        let when = (x["when"] as? String) ?? ""
        let tasks = ((x["tasks"] as? [String]) ?? [])
            .joined(separator: " → ")
        return [when, tasks].filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private func row(_ x: [String: Any]) -> some View {
        let isActive = x["active"] as? Bool ?? false
        let next = (x["next"] as? String) ?? ""
        var parts = [(x["when"] as? String) ?? ""]
        if !next.isEmpty { parts.append("nächste: \(next)") }
        if !isActive { parts.append("pausiert") }
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")

        return Button {
            active = x
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(isActive ? Brand.text : Brand.muted)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text((x["name"] as? String) ?? "")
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

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/schedules")
            items = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func create() async {
        guard await formSheet(
            title: "Neuer Zeitplan",
            fields: [
                SheetField(name: "type", label: "Was", kind: .select,
                           value: "restart",
                           options: ["restart": "Neustart",
                                     "backup": "Backup",
                                     "start": "Starten",
                                     "stop": "Stoppen",
                                     "command": "Befehl ausführen"]),
                SheetField(name: "command",
                           label: "Befehl (nur bei „Befehl ausführen“)"),
                SheetField(name: "time", label: "Uhrzeit (HH:MM)",
                           value: "04:00"),
                SheetField(name: "day", label: "Wann", kind: .select,
                           value: "*",
                           options: ["*": "Jeden Tag", "1": "Montags",
                                     "2": "Dienstags", "3": "Mittwochs",
                                     "4": "Donnerstags", "5": "Freitags",
                                     "6": "Samstags", "0": "Sonntags"])
            ],
            button: "Speichern",
            submit: { v in
                var body: [String: Any] = [
                    "type": v["type"] ?? "",
                    "time": v["time"] ?? "",
                    "day": v["day"] ?? "",
                    "warn": false
                ]
                let cmd = (v["command"] as? String) ?? ""
                body["command"] = cmd.isEmpty ? NSNull() : cmd
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/schedules",
                              body: body)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func toggle(_ x: [String: Any]) async {
        guard let sid = (x["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api.post(
                "/servers/\(serverId)/schedules/\(sid)/toggle", body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func remove(_ x: [String: Any]) async {
        guard let sid = (x["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api
                .delete("/servers/\(serverId)/schedules/\(sid)")
            ToastCenter.shared.show((r.data["message"] as? String)
                                    ?? "Gelöscht")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Minecraft-Einstellungen – GET/PUT /servers/{id}/properties ──────────────

struct PropertiesView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var fields: [[String: Any]] = []
    @State private var values: [String: String] = [:]
    @State private var loading = true
    @State private var saving = false
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, fields.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && fields.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Gelten nach einem Neustart.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(fields.enumerated()),
                                    id: \.offset) { _, f in
                                fieldRow(f)
                            }
                            Button {
                                Task { await save() }
                            } label: {
                                if saving {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                } else {
                                    Text("Speichern")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(saving)
                            .padding(.top, 4)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Minecraft-Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if fields.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private func fieldRow(_ f: [String: Any]) -> some View {
        let key = (f["key"] as? String) ?? ""
        let type = (f["type"] as? String) ?? ""
        let label = (f["label"] as? String) ?? ""
        let help = (f["help"] as? String) ?? ""

        switch type {
        case "bool":
            Toggle(isOn: Binding(
                get: { values[key] == "true" },
                set: { values[key] = $0 ? "true" : "false" }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.system(size: 16))
                    if !help.isEmpty {
                        Text(help)
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                }
            }
            .tint(Brand.accent)
        case "select":
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                Picker(label, selection: Binding(
                    get: { values[key] ?? "" },
                    set: { values[key] = $0 }
                )) {
                    let opts = (f["options"] as? [String: String]) ?? [:]
                    ForEach(Array(opts.keys.sorted()), id: \.self) { k in
                        Text(opts[k] ?? k).tag(k)
                    }
                }
                .pickerStyle(.menu)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(help.isEmpty ? label : "\(label) · \(help)")
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                TextField(label, text: Binding(
                    get: { values[key] ?? "" },
                    set: { values[key] = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .keyboardType(type == "number" ? .numbersAndPunctuation
                                               : .default)
            }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api
                .get("/servers/\(serverId)/properties")
            fields = (r.data["fields"] as? [[String: Any]]) ?? []
            var map: [String: String] = [:]
            for f in fields {
                if let k = f["key"] as? String {
                    map[k] = "\(f["value"] ?? "")"
                }
            }
            values = map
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
        do {
            let r = try await session.api.put(
                "/servers/\(serverId)/properties",
                body: ["values": values])
            ToastCenter.shared.show((r.data["message"] as? String)
                                    ?? "Gespeichert")
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        saving = false
    }
}

// ── Version & Spiel – GET /servers/{id}/versions, POST /version, /game ──────

struct VersionView: View {
    let serverId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    if let n = router.serverNames[serverId] {
                        Text(n).font(.system(size: 14))
                            .foregroundStyle(Brand.muted)
                    }
                    if let variable = d["variable"] as? [String: Any] {
                        CardBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(variable["name"] ?? "")")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text("\(variable["value"] ?? "–")")
                                    .font(.system(size: 22, weight: .heavy))
                                Button {
                                    Task { await changeVersion() }
                                } label: {
                                    Text("Version wechseln")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                                .padding(.top, 4)
                                Text("Der Server installiert die Version und startet neu, Welten bleiben. Sicherheitshalber vorher ein Backup machen.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                    }
                    let games = (d["games"] as? [[String: Any]]) ?? []
                    if games.count > 1 {
                        CardBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Spiel")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text("\(d["game"] ?? "–")")
                                    .font(.system(size: 22, weight: .heavy))
                                Button {
                                    Task { await changeGame() }
                                } label: {
                                    Text("Anderes Spiel")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .padding(.top, 4)
                                Text("Das neue Spiel wird frisch installiert. Dateien vom alten Spiel bleiben, also vorher Backup machen und aufräumen.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                    } else if d["variable"] == nil {
                        EmptyBox(icon: "square.stack.3d.up",
                                 text: "Für dieses Spiel gibt es nichts umzustellen.")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Version & Spiel")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/versions")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func changeVersion() async {
        let variable = d["variable"] as? [String: Any]
        let versions = ((d["versions"] as? [String]) ?? [])
        let current = "\(variable?["value"] ?? "")"
        var opts: [String: String] = [:]
        if !current.isEmpty && !versions.contains(current) {
            opts[current] = current
        }
        for v in versions where !v.isEmpty {
            opts[v] = v
        }
        guard await formSheet(
            title: "Version wechseln",
            fields: [
                SheetField(name: "version", label: "Version", kind: .select,
                           value: current, options: opts),
                SheetField(name: "current_password", label: "Dein Passwort",
                           kind: .password)
            ],
            button: "Wechseln",
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/servers/\(self.serverId)/version",
                        body: ["version": v["version"] ?? "",
                               "current_password":
                                v["current_password"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func changeGame() async {
        let games = (d["games"] as? [[String: Any]]) ?? []
        let currentGame = "\(d["game"] ?? "")"
        var opts: [String: String] = [:]
        for g in games {
            let name = "\(g["name"] ?? "")"
            if name != currentGame, let gid = g["id"] {
                opts["\(gid)"] = name
            }
        }
        let serverName = router.serverNames[serverId] ?? ""
        guard await formSheet(
            title: "Anderes Spiel",
            text: "Tippe zur Bestätigung „\(serverName)“.",
            fields: [
                SheetField(name: "egg_id", label: "Neues Spiel",
                           kind: .select, options: opts),
                SheetField(name: "confirm", label: "Servername"),
                SheetField(name: "current_password", label: "Dein Passwort",
                           kind: .password)
            ],
            button: "Spiel wechseln",
            danger: true,
            submit: { v in
                var body: [String: Any] = [
                    "confirm": v["confirm"] ?? "",
                    "current_password": v["current_password"] ?? ""
                ]
                if let gid = Int((v["egg_id"] as? String) ?? "") {
                    body["egg_id"] = gid
                } else {
                    body["egg_id"] = NSNull()
                }
                do {
                    _ = try await self.session.api.post(
                        "/servers/\(self.serverId)/game", body: body)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        // Flutter: context.pop() nach erfolgreichem Wechsel.
        dismiss()
    }
}
