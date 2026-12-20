import SwiftUI
import UIKit

// ── Mods & Modpacks – GET/POST/DELETE /servers/{id}/mods, .../mods/search ───

struct ModsView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var modpacks = false
    @State private var source = "modrinth"
    @State private var installed: [[String: Any]] = []
    @State private var results: [[String: Any]] = []
    @State private var searching = false
    @State private var searchError: String?
    @State private var loading = true
    @State private var err: String?
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, installed.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && installed.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Danach den Server neu starten.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    if modpacks {
                        Picker("Quelle", selection: Binding(
                            get: { source },
                            set: { v in
                                source = v
                                Task { await search() }
                            }
                        )) {
                            Text("Mods").tag("modrinth")
                            Text("Modpacks").tag("curseforge")
                        }
                        .pickerStyle(.segmented)
                    }

                    HStack(spacing: 10) {
                        TextField("z. B. LuckPerms, WorldEdit", text: $query)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .focused($searchFocused)
                            .onSubmit { Task { await search() } }
                        Button {
                            Task { await search() }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Brand.accent)
                    }

                    if searching {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                    } else if let searchError {
                        EmptyBox(icon: "magnifyingglass",
                                 text: searchError)
                    } else if !results.isEmpty {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(Array(results.enumerated()),
                                        id: \.offset) { _, m in
                                    resultRow(m)
                                }
                            }
                        }
                    } else {
                        EmptyBox(icon: "magnifyingglass",
                                 text: "Nichts gefunden.")
                    }

                    if !installed.isEmpty {
                        SectionTitle("Hier installiert")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(Array(installed.enumerated()),
                                        id: \.offset) { _, m in
                                    installedRow(m)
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
        .navigationTitle("Plugins & Mods")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if installed.isEmpty && err == nil { Task { await load() } } }
    }

    private func resultRow(_ m: [String: Any]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(m["title"] ?? "")")
                    .font(.system(size: 16))
                    .foregroundStyle(Brand.text)
                Text("\(m["description"] ?? "")")
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                Task { await install("\(m["id"] ?? "")") }
            } label: {
                Text("Installieren")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.bordered)
            .tint(Brand.cardAlt)
            .foregroundStyle(Brand.text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func installedRow(_ m: [String: Any]) -> some View {
        let status = (m["status"] as? String) ?? ""
        var parts = [(m["version"] as? String) ?? ""]
        if status == "pending" { parts.append("wird installiert …") }
        else if status == "failed" { parts.append("fehlgeschlagen") }
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        let removable = m["removable"] as? Bool ?? false

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(m["name"] ?? "")")
                    .font(.system(size: 16))
                    .foregroundStyle(Brand.text)
                if !sub.isEmpty {
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
            }
            Spacer()
            if removable {
                Button {
                    Task { await remove(m) }
                } label: {
                    Text("Entfernen")
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/mods")
            modpacks = r.data["modpacks"] as? Bool ?? false
            installed = (r.data["installed"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
        if err == nil { await search() }
    }

    private func search() async {
        searching = true
        searchError = nil
        let q = query.trimmingCharacters(in: .whitespaces)
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        do {
            let r = try await session.api.get(
                "/servers/\(serverId)/mods/search?source=\(source)&q=\(q)")
            results = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            searchError = e.message
            results = []
        } catch {
            searchError = "Etwas ist schiefgelaufen."
            results = []
        }
        searching = false
    }

    private func install(_ modId: String) async {
        if source == "curseforge" {
            let ok = await confirmAsk(
                title: "Das Pack wird in den Serverordner entpackt und kann Dateien überschreiben. Mach vorher ein Backup und stopp den Server.",
                okLabel: "Installieren")
            guard ok else { return }
        }
        do {
            let r = try await session.api.post(
                "/servers/\(serverId)/mods",
                body: ["source": source, "id": modId])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func remove(_ m: [String: Any]) async {
        guard let mid = m["id"] else { return }
        do {
            let r = try await session.api
                .delete("/servers/\(serverId)/mods/\(mid)")
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Öffentliche Seite – GET/PUT /servers/{id}/page, PUT .../address ─────────

struct PageView: View {
    let serverId: String
    @EnvironmentObject var session: Session

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var saving = false
    @State private var err: String?

    @State private var subdomain = ""
    @State private var slug = ""
    @State private var tagline = ""
    @State private var description = ""
    @State private var discord = ""
    @State private var website = ""
    @State private var color = "#3d6bff"
    @State private var enabled = false
    @State private var listed = false
    @State private var tags: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Live-Status, Adresse und Vote-Button für deine Spieler.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    let sub = d["subdomain"] as? [String: Any]
                    if let sub {
                        CardBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Einfache Adresse")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                HStack(spacing: 4) {
                                    TextField("meinserver", text: $subdomain)
                                        .textFieldStyle(.roundedBorder)
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.never)
                                        .frame(maxWidth: 220)
                                    Text(".\(sub["domain"] ?? "")")
                                        .font(.system(size: 15))
                                        .foregroundStyle(Brand.muted)
                                    Spacer()
                                    Button {
                                        Task { await saveAddress() }
                                    } label: {
                                        Image(systemName: "checkmark")
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(Brand.accent)
                                }
                                Text((sub["minecraft"] as? Bool) == true
                                     ? "Spieler joinen ohne Port. Leer = Adresse entfernen."
                                     : "Bei diesem Spiel hängen Spieler noch den Port an.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                    }

                    let isPublic = d["public"] as? Bool ?? false
                    if isPublic {
                        let rawUrl = "\(d["url"] ?? "")"
                        let cleanUrl = rawUrl.replacingOccurrences(
                            of: "https?://", with: "",
                            options: .regularExpression)
                        CardBox {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Deine Seite")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text(cleanUrl)
                                    .font(.system(size: 17, weight: .bold))
                                HStack(spacing: 24) {
                                    stat("\(d["views"] ?? 0)", "Besuche")
                                    stat("\(d["votes"] ?? 0)",
                                         "Stimmen (30 Tage)")
                                }
                                Button {
                                    if let u = URL(string: rawUrl) {
                                        UIApplication.shared.open(u)
                                    }
                                } label: {
                                    Label("Seite öffnen",
                                          systemImage: "arrow.up.forward")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                                HStack(spacing: 8) {
                                    Button {
                                        copy(rawUrl)
                                    } label: {
                                        Label("Link kopieren",
                                              systemImage: "doc.on.doc")
                                            .font(.subheadline
                                                .weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    Button {
                                        copy("\(d["widget"] ?? "")")
                                    } label: {
                                        Label("Widget-Link",
                                              systemImage: "doc.on.doc")
                                            .font(.subheadline
                                                .weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }

                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("Seite ist online", isOn: $enabled)
                                .tint(Brand.accent)
                            if d["list_enabled"] as? Bool == true {
                                Toggle(isOn: $listed) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("In der Serverliste zeigen")
                                            .font(.system(size: 16))
                                        Text("Spieler finden dich dort und können voten")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Brand.muted)
                                    }
                                }
                                .tint(Brand.accent)
                            }
                            labeledField("Adresse · \(base())…",
                                         text: $slug, limit: 40)
                            labeledField("Kurzbeschreibung",
                                         text: $tagline, limit: 120)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Über den Server")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                TextEditor(text: $description)
                                    .frame(minHeight: 100)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Brand.muted.opacity(0.4))
                                    )
                                Text("\(description.count) / 3000")
                                    .font(.caption2)
                                    .foregroundStyle(Brand.muted)
                                    .frame(maxWidth: .infinity,
                                           alignment: .trailing)
                            }

                            Text("Tags (bis zu 6)")
                                .font(.system(size: 14, weight: .medium))
                            let allTags = (d["all_tags"] as? [String]) ?? []
                            if !allTags.isEmpty {
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(
                                        minimum: 90), spacing: 8)],
                                    spacing: 8) {
                                    ForEach(allTags, id: \.self) { t in
                                        Button {
                                            if tags.contains(t) {
                                                tags.remove(t)
                                            } else if tags.count < 6 {
                                                tags.insert(t)
                                            }
                                        } label: {
                                            Text(t)
                                                .font(.system(size: 13))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .background(
                                                    tags.contains(t)
                                                        ? Brand.accent.opacity(
                                                            0.25)
                                                        : Brand.cardAlt,
                                                    in: Capsule())
                                                .foregroundStyle(
                                                    tags.contains(t)
                                                        ? Brand.accentText
                                                        : Brand.text)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            labeledField("Discord-Einladung", text: $discord,
                                         hint: "https://discord.gg/…")
                            labeledField("Website", text: $website,
                                         hint: "https://")
                            labeledField("Farbe (RRGGBB, z. B. #3d6bff)",
                                         text: $color)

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
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Öffentliche Seite")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: 22, weight: .heavy))
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Brand.muted)
        }
    }

    private func labeledField(_ label: String, text: Binding<String>,
                              hint: String = "", limit: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Brand.muted)
            TextField(hint.isEmpty ? label : hint, text: text)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .onChange(of: text.wrappedValue) { nv in
                    if limit > 0 && nv.count > limit {
                        text.wrappedValue = String(nv.prefix(limit))
                    }
                }
        }
    }

    private func base() -> String {
        "\(d["base"] ?? "")".replacingOccurrences(of: "https?://", with: "",
                                                  options: .regularExpression)
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        ToastCenter.shared.show("Kopiert")
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/servers/\(serverId)/page")
            d = r.data as? [String: Any] ?? [:]
            let p = d["page"] as? [String: Any] ?? [:]
            let sub = d["subdomain"] as? [String: Any]
            subdomain = "\(sub?["value"] ?? "")"
            slug = "\(p["slug"] ?? "")"
            tagline = "\(p["tagline"] ?? "")"
            description = "\(p["description"] ?? "")"
            discord = "\(p["discord_url"] ?? "")"
            website = "\(p["website_url"] ?? "")"
            color = "\(p["color"] ?? "#3d6bff")"
            enabled = p["enabled"] as? Bool ?? false
            listed = p["listed"] as? Bool ?? false
            tags = Set((p["tags"] as? [String]) ?? [])
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func saveAddress() async {
        let v = subdomain.trimmingCharacters(in: .whitespaces)
            .lowercased()
        do {
            let r = try await session.api.put(
                "/servers/\(serverId)/address",
                body: ["subdomain": v.isEmpty ? NSNull() : v])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        let body: [String: Any] = [
            "enabled": enabled,
            "listed": listed,
            "slug": slug.trimmingCharacters(in: .whitespaces).lowercased(),
            "tagline": tagline.isEmpty ? NSNull() : tagline,
            "description": description.isEmpty ? NSNull() : description,
            "tags": Array(tags),
            "discord_url": discord.isEmpty ? NSNull() : discord,
            "website_url": website.isEmpty ? NSNull() : website,
            "color": color
        ]
        do {
            let r = try await session.api.put(
                "/servers/\(serverId)/page", body: body)
            ToastCenter.shared.show((r.data["message"] as? String)
                                    ?? "Gespeichert")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        saving = false
    }
}
