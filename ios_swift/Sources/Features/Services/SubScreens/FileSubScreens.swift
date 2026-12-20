import SwiftUI
import UIKit

// ── Backups – GET/POST /servers/{id}/backups, Download/Lock/Restore/Delete ──

struct BackupsView: View {
    let serverId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var items: [[String: Any]] = []
    @State private var limit = 0
    @State private var loading = true
    @State private var err: String?
    @State private var active: [String: Any]?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, items.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    if let n = router.serverNames[serverId] {
                        Text(n).font(.system(size: 14))
                            .foregroundStyle(Brand.muted)
                    }
                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Belegt")
                                .font(.system(size: 12))
                                .foregroundStyle(Brand.muted)
                            Text("\(items.count) von \(limit)")
                                .font(.system(size: 22, weight: .heavy))
                            Button {
                                Task { await create() }
                            } label: {
                                Label("Backup erstellen",
                                      systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(items.count >= limit)
                            if items.count >= limit {
                                Text("Alle Plätze belegt. Lösch ein altes Backup, gesperrte zuerst entsperren.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                    }
                    if items.isEmpty {
                        EmptyBox(icon: "archivebox",
                                 text: "Noch keine Backups.")
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(Array(items.enumerated()),
                                        id: \.offset) { _, b in
                                    row(b)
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
        .navigationTitle("Backups")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty { Task { await load() } } }
        .confirmationDialog(
            active?["name"] as? String ?? "Backup",
            isPresented: Binding(get: { active != nil },
                                 set: { if !$0 { active = nil } }),
            presenting: active
        ) { b in
            let uuid = (b["uuid"] as? String) ?? ""
            let done = b["done"] as? Bool ?? false
            let ok = b["ok"] as? Bool ?? false
            let locked = b["locked"] as? Bool ?? false
            if done && ok {
                Button("Herunterladen") {
                    Task { await download(uuid) }
                }
                Button("Wiederherstellen") {
                    Task { await restore(b, uuid: uuid) }
                }
            }
            Button(locked ? "Entsperren" : "Sperren") {
                Task { await toggleLock(uuid) }
            }
            if !locked {
                Button("Löschen", role: .destructive) {
                    Task { await remove(b, uuid: uuid) }
                }
            }
            Button("Abbrechen", role: .cancel) { active = nil }
        } message: { b in
            Text(dialogMessage(b))
        }
    }

    private func dialogMessage(_ b: [String: Any]) -> String {
        let done = b["done"] as? Bool ?? false
        let ok = b["ok"] as? Bool ?? false
        let locked = b["locked"] as? Bool ?? false
        var parts: [String] = []
        if !done {
            parts.append("Läuft …")
        } else if ok {
            parts.append(formatBytes(
                (b["size"] as? NSNumber)?.doubleValue ?? 0))
        } else {
            parts.append("Fehlgeschlagen")
        }
        let created = (b["created"] as? String) ?? ""
        let d = fmtDate(created)
        if !d.isEmpty { parts.append(d) }
        if locked { parts.append("gesperrt") }
        var msg = parts.joined(separator: " · ")
        if done && ok { msg += "\n\nAktion wählen:" }
        return msg
    }

    private func row(_ b: [String: Any]) -> some View {
        let locked = b["locked"] as? Bool ?? false
        let done = b["done"] as? Bool ?? false
        let ok = b["ok"] as? Bool ?? false
        let status = !done ? "Läuft …"
            : ok ? formatBytes((b["size"] as? NSNumber)?.doubleValue ?? 0)
            : "Fehlgeschlagen"
        let created = fmtDate((b["created"] as? String) ?? "")
        let sub = [status, created].filter { !$0.isEmpty }
            .joined(separator: " · ")

        return Button {
            active = b
        } label: {
            HStack(spacing: 14) {
                Image(systemName: locked ? "lock" : "archivebox")
                    .imageScale(.medium)
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(b["name"] as? String ?? "")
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
            let r = try await session.api.get("/servers/\(serverId)/backups")
            items = (r.data["items"] as? [[String: Any]]) ?? []
            limit = (r.data["limit"] as? NSNumber)?.intValue ?? 0
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func create() async {
        guard let vals = await formSheet(
            title: "Backup erstellen",
            fields: [SheetField(name: "name", label: "Name (optional)")],
            button: "Erstellen",
            submit: { v in
                var body: [String: Any] = [:]
                let name = (v["name"] as? String) ?? ""
                if !name.isEmpty { body["name"] = name }
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/backups",
                              body: body)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) else { return }
        _ = vals
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        await load()
    }

    private func download(_ uuid: String) async {
        do {
            let r = try await session.api
                .get("/servers/\(serverId)/backups/\(uuid)/download")
            if let urlStr = r.data["url"] as? String,
               let u = URL(string: urlStr) {
                _ = await UIApplication.shared.open(u)
            }
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func restore(_ b: [String: Any], uuid: String) async {
        guard await formSheet(
            title: "Backup wiederherstellen?",
            text: "Der Server wird gestoppt und auf den Stand des Backups zurückgesetzt.",
            fields: [SheetField(
                name: "truncate", label: "Vorher alle Dateien löschen?",
                kind: .select, value: "0",
                options: ["0": "Nein, nur überschreiben",
                          "1": "Ja, Server vorher leeren"])],
            button: "Wiederherstellen",
            danger: true,
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/servers/\(self.serverId)/backups/\(uuid)/restore",
                        body: ["truncate": (v["truncate"] as? String) == "1"])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func toggleLock(_ uuid: String) async {
        do {
            _ = try await session.api
                .post("/servers/\(serverId)/backups/\(uuid)/lock", body: [:])
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func remove(_ b: [String: Any], uuid: String) async {
        guard await formSheet(
            title: "Backup löschen?",
            text: "„\(b["name"] as? String ?? "")“ ist danach weg.",
            fields: [],
            button: "Löschen",
            danger: true,
            submit: { _ in
                do {
                    _ = try await self.session.api
                        .delete("/servers/\(self.serverId)/backups/\(uuid)")
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }
}

// ── Datenbanken – GET/POST/DELETE /servers/{id}/databases, rotate ───────────

struct DatabasesView: View {
    let serverId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var items: [[String: Any]] = []
    @State private var limit = 0
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, items.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    if let n = router.serverNames[serverId] {
                        Text(n).font(.system(size: 14))
                            .foregroundStyle(Brand.muted)
                    }
                    CardBox {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Belegt")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text("\(items.count) von \(limit)")
                                    .font(.system(size: 22, weight: .heavy))
                            }
                            Spacer()
                            Button {
                                Task { await create() }
                            } label: {
                                Label("Anlegen", systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(items.count >= limit)
                        }
                    }
                    if items.isEmpty {
                        EmptyBox(icon: "cylinder.split.1x2",
                                 text: "Noch keine Datenbanken.")
                    } else {
                        ForEach(Array(items.enumerated()),
                                id: \.offset) { _, db in
                            dbCard(db)
                        }
                        Text("Antippen zum Kopieren.")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Datenbanken")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
    }

    private func dbCard(_ db: [String: Any]) -> some View {
        let dbId = (db["id"] as? NSNumber)?.intValue ?? 0
        let remote = (db["remote"] as? String) ?? "%"
        let rows: [(icon: String, label: String, value: String)] = [
            ("globe", "Host", "\(db["host"] ?? "")"),
            ("cylinder.split.1x2", "Datenbank", "\(db["name"] ?? "")"),
            ("person", "Benutzer", "\(db["user"] ?? "")"),
            ("key", "Passwort", "••••••••••")
        ]
        return CardBox(padding: EdgeInsets()) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: "cylinder.split.1x2")
                        .foregroundStyle(Brand.text)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(db["name"] ?? "")")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.text)
                        Text("Zugriff von \(remote == "%" ? "überall" : remote)")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    Button {
                        UIPasteboard.general.string = r.value
                        ToastCenter.shared.show("Kopiert")
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: r.icon)
                                .imageScale(.medium)
                                .foregroundStyle(Brand.muted)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text(r.value)
                                    .font(.system(.callout, design: .monospaced))
                                    .foregroundStyle(Brand.text)
                            }
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .imageScale(.medium)
                                .foregroundStyle(Brand.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    Task { await rotate(dbId) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .imageScale(.medium)
                            .foregroundStyle(Brand.text)
                            .frame(width: 24)
                        Text("Neues Passwort")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.text)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await remove(db, dbId: dbId) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "trash")
                            .imageScale(.medium)
                            .foregroundStyle(Brand.error)
                            .frame(width: 24)
                        Text("Löschen")
                            .font(.system(size: 16))
                            .foregroundStyle(Brand.error)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/databases")
            items = (r.data["items"] as? [[String: Any]]) ?? []
            limit = (r.data["limit"] as? NSNumber)?.intValue ?? 0
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func create() async {
        guard await formSheet(
            title: "Datenbank anlegen",
            fields: [
                SheetField(name: "name",
                           label: "Name (Buchstaben, Zahlen, _)"),
                SheetField(name: "remote", label: "Zugriff erlauben von",
                           value: "%")
            ],
            button: "Anlegen",
            submit: { v in
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/databases",
                              body: v)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func rotate(_ dbId: Int) async {
        guard await formSheet(
            title: "Neues Passwort setzen?",
            text: "Das alte Passwort funktioniert danach nicht mehr. Trag das neue in deiner Server-Konfiguration ein.",
            fields: [],
            button: "Neues Passwort",
            submit: { _ in
                do {
                    _ = try await self.session.api.post(
                        "/servers/\(self.serverId)/databases/\(dbId)/rotate",
                        body: [:])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func remove(_ db: [String: Any], dbId: Int) async {
        guard await formSheet(
            title: "„\(db["name"] ?? "")“ löschen?",
            text: "Alle Daten in dieser Datenbank sind danach weg.",
            fields: [],
            button: "Löschen",
            danger: true,
            submit: { _ in
                do {
                    _ = try await self.session.api
                        .delete("/servers/\(self.serverId)/databases/\(dbId)")
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }
}

// ── Startparameter – GET/PUT /servers/{id}/startup ──────────────────────────

struct StartupView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var command = ""
    @State private var variables: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, variables.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && variables.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Änderungen gelten nach einem Neustart.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    CardBox {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Startbefehl")
                                .font(.system(size: 12))
                                .foregroundStyle(Brand.muted)
                            Text(command)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(Brand.muted)
                        }
                    }
                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            ForEach(Array(variables.enumerated()),
                                    id: \.offset) { _, v in
                                variableRow(v)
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
        .navigationTitle("Startparameter")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if variables.isEmpty && err == nil { Task { await load() } } }
    }

    private func variableRow(_ v: [String: Any]) -> some View {
        let editable = v["editable"] as? Bool ?? false
        let value = (v["value"] as? String) ?? ""
        let help = (v["description"] as? String) ?? ""

        return Button {
            guard editable else { return }
            Task { await edit(v) }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text((v["name"] as? String) ?? "")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                    Text(value.isEmpty ? "–" : value)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(Brand.text)
                    if !help.isEmpty {
                        Text(help)
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                Image(systemName: editable ? "chevron.right" : "lock")
                    .imageScale(.medium)
                    .foregroundStyle(editable ? Brand.muted : Brand.muted)
                    .opacity(editable ? 1 : 0.7)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!editable)
        .opacity(editable ? 1 : 0.75)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/startup")
            command = (r.data["command"] as? String) ?? ""
            variables = (r.data["variables"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func edit(_ v: [String: Any]) async {
        let rules = (v["rules"] as? String) ?? ""
        let yesNo = rules.contains("boolean")
            || rules.contains("in:0,1") || rules.contains("in:true,false")
        let opts: [String: String]
        if yesNo {
            opts = rules.contains("true")
                ? ["true": "Ja (true)", "false": "Nein (false)"]
                : ["1": "Ja (1)", "0": "Nein (0)"]
        } else {
            opts = [:]
        }
        let field = yesNo
            ? SheetField(name: "value", label: "Wert", kind: .select,
                         value: (v["value"] as? String) ?? "",
                         options: opts)
            : SheetField(name: "value", label: "Wert",
                         value: (v["value"] as? String) ?? "")
        guard await formSheet(
            title: (v["name"] as? String) ?? "",
            text: (v["description"] as? String) ?? "",
            fields: [field],
            button: "Speichern",
            submit: { vals in
                do {
                    _ = try await self.session.api.put(
                        "/servers/\(self.serverId)/startup",
                        body: ["key": v["env"] ?? "",
                               "value": vals["value"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }
}

// ── Mitglieder – GET/POST/PUT/DELETE /servers/{id}/members ──────────────────

private let kPerms: [String: String] = [
    "power": "Starten und stoppen",
    "backups": "Backups",
    "databases": "Datenbanken",
    "settings": "Einstellungen",
    "panel": "Zugang zum Game-Panel (Dateien, Konsole)"
]

struct MembersView: View {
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
                    Text("Bis zu 10 Personen können mitverwalten.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    Button {
                        Task { await invite() }
                    } label: {
                        Label("Jemanden einladen",
                              systemImage: "person.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)

                    if items.isEmpty {
                        EmptyBox(icon: "person.2",
                                 text: "Noch niemand eingeladen.")
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(items.indices, id: \.self) { i in
                                    memberRow(items[i])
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
        .navigationTitle("Mitglieder")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
        .confirmationDialog(
            (active?["name"] as? String) ?? (active?["email"] as? String) ?? "",
            isPresented: Binding(get: { active != nil },
                                 set: { if !$0 { active = nil } }),
            presenting: active
        ) { m in
            Button("Rechte ändern") {
                Task { await editPerms(m) }
            }
            Button("Zugriff entfernen", role: .destructive) {
                Task { await remove(m) }
            }
            Button("Abbrechen", role: .cancel) { active = nil }
        } message: { m in
            Text((m["email"] as? String) ?? "")
        }
    }

    private func memberRow(_ m: [String: Any]) -> some View {
        let accepted = m["accepted"] as? Bool ?? false
        let email = (m["email"] as? String) ?? ""
        let perms = ((m["permissions"] as? [String]) ?? [])
            .map { (kPerms[$0] ?? $0).split(separator: "(").first.map(String.init)
                ?? (kPerms[$0] ?? $0) }
            .joined(separator: ", ")
        let line2 = accepted ? email : "Einladung offen · \(email)"
        let line3 = perms.isEmpty ? "Nur ansehen" : perms

        return Button {
            active = m
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text((m["name"] as? String) ?? email)
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                    Text(line2)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                    Text(line3)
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
            let r = try await session.api.get("/servers/\(serverId)/members")
            items = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func invite() async {
        guard await formSheet(
            title: "Einladen",
            text: "Die Person bekommt eine E-Mail und braucht ein Your-Hoster-Konto mit dieser Adresse.",
            fields: [
                SheetField(name: "email", label: "E-Mail-Adresse",
                           kind: .email),
                SheetField(name: "permissions", label: "Darf",
                           kind: .checks, options: kPerms,
                           checked: ["power"])
            ],
            button: "Einladung senden",
            submit: { v in
                do {
                    _ = try await self.session.api
                        .post("/servers/\(self.serverId)/members", body: v)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func editPerms(_ m: [String: Any]) async {
        guard let mid = (m["id"] as? NSNumber)?.intValue else { return }
        guard await formSheet(
            title: "Rechte",
            fields: [SheetField(
                name: "permissions", label: "Darf", kind: .checks,
                options: kPerms,
                checked: (m["permissions"] as? [String]) ?? [])],
            button: "Speichern",
            submit: { v in
                do {
                    _ = try await self.session.api.put(
                        "/servers/\(self.serverId)/members/\(mid)",
                        body: v)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func remove(_ m: [String: Any]) async {
        guard let mid = (m["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api
                .delete("/servers/\(serverId)/members/\(mid)")
            let msg = (r.data["message"] as? String) ?? "Entfernt"
            ToastCenter.shared.show(msg)
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}
