import SwiftUI
import UIKit

// ── Team-Modus (nur Admin/Support) – GET /team ──────────────────────────────

struct TeamView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Tickets, Nodes und Server auf einen Blick.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    HStack(spacing: 10) {
                        meter("Offene Tickets", "\(d["tickets_open"] ?? 0)",
                              "\(d["tickets_mine"] ?? 0) für dich")
                        meter("Neue Abos heute",
                              "\(d["new_subs_today"] ?? 0)",
                              d["today"] != nil
                                ? "Einnahmen \(d["today"] ?? "")" : "")
                    }

                    let mrr = "\(d["mrr"] ?? "")"
                    if !mrr.isEmpty {
                        CardBox {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Monatlich wiederkehrend")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text(mrr)
                                    .font(.system(size: 30, weight: .heavy))
                            }
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            let onDuty = ((d["on_duty"] as? [Any]) ?? [])
                                .map { "\($0)" }
                            navRow("envelope", "Tickets",
                                   onDuty.isEmpty
                                    ? "Gerade niemand im Dienst"
                                    : "Im Dienst: \(onDuty.joined(separator: ", "))") {
                                router.pushAccount(.teamTickets)
                            }
                            navRow("server.rack", "Server suchen",
                                   "Name, Kunde oder E-Mail · Start/Stopp") {
                                router.pushAccount(.teamServers)
                            }
                        }
                    }

                    let nodes = (d["nodes"] as? [[String: Any]]) ?? []
                    if !nodes.isEmpty {
                        SectionTitle("Nodes")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(nodes.indices, id: \.self) { i in
                                    nodeRow(nodes[i])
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
        .navigationTitle("Team")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func meter(_ label: String, _ value: String,
                       _ sub: String) -> some View {
        CardBox {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                Text(value)
                    .font(.system(size: 26, weight: .heavy))
                if !sub.isEmpty {
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func navRow(_ icon: String, _ title: String, _ sub: String,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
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

    private func nodeRow(_ n: [String: Any]) -> some View {
        let up = n["up"] as? Bool ?? false
        var sub = "RAM \(n["memory"] ?? "–") % · Speicher \(n["disk"] ?? "–") %"
        if !up { sub = "nicht erreichbar" }
        return HStack(spacing: 14) {
            Image(systemName: up ? "checkmark.circle" : "xmark.circle")
                .foregroundStyle(up ? Brand.success : Brand.error)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(n["name"] ?? "")")
                    .font(.system(size: 16))
                    .foregroundStyle(Brand.text)
                Text(sub)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/team")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Team-Ticketliste – GET /team/tickets?status= ────────────────────────────

struct TeamTicketsView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var status = "open"
    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Status", selection: $status) {
                Text("Offen").tag("open")
                Text("Beantwortet").tag("answered")
                Text("Zu").tag("closed")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .onChange(of: status) { _ in
                Task { await load() }
            }

            if let err, items.isEmpty && !loading {
                FailureView(message: err) { Task { await load() } }
            } else if loading && items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    if items.isEmpty {
                        EmptyBox(icon: "checkmark",
                                 text: "Nichts offen.")
                            .padding(.top, 40)
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(items.indices, id: \.self) { i in
                                    row(items[i])
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .scrollIndicators(.hidden)
                .refreshable { await load() }
            }
        }
        .navigationTitle("Tickets")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
    }

    private func row(_ t: [String: Any]) -> some View {
        let high = t["priority"] as? String == "high"
        var parts = ["#\(t["id"] ?? "")", "\(t["user"] ?? "")",
                     "\(t["last"] ?? "")"]
        if t["mine"] as? Bool == true { parts.append("dir zugewiesen") }
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")

        return Button {
            router.pushAccount(.teamTicket("\(t["id"] ?? "")"))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "envelope")
                    .foregroundStyle(high ? Brand.error : Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(t["subject"] ?? "")")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .imageScale(.large)
                    .foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api
                .get("/team/tickets?status=\(status)")
            items = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Team-Ticketdetail – GET/POST /team/tickets/{id} (+ draft, reply) ────────

struct TeamTicketView: View {
    let ticketId: String
    @EnvironmentObject var session: Session

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var sending = false
    @State private var internalNote = false
    @State private var closeAfter = false
    @State private var err: String?
    @State private var bodyText = ""

    private var user: [String: Any] { d["user"] as? [String: Any] ?? [:] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("\(d["subject"] ?? "")")
                        .font(.system(size: 22, weight: .heavy))
                    Text(metaLine)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)

                    let notes = "\(user["notes"] ?? "")"
                    let tags = ((user["tags"] as? [Any]) ?? [])
                        .map { "\($0)" }
                    if !notes.isEmpty || !tags.isEmpty {
                        CardBox {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Notizen")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                if !tags.isEmpty {
                                    Text(tags.joined(separator: ", "))
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                                if !notes.isEmpty {
                                    Text(notes)
                                        .font(.system(size: 14))
                                }
                            }
                        }
                    }

                    let messages = (d["messages"] as? [[String: Any]]) ?? []
                    ForEach(messages.indices, id: \.self) { i in
                        messageBox(messages[i])
                    }

                    let templates = (d["templates"] as? [[String: Any]])
                        ?? []
                    if d["ai"] as? Bool == true || !templates.isEmpty {
                        FlowRow(spacing: 8) {
                            if d["ai"] as? Bool == true {
                                chip("KI-Vorschlag") {
                                    Task { await aiDraft() }
                                }
                            }
                            ForEach(templates.indices, id: \.self) { i in
                                chip("\(templates[i]["title"] ?? "")") {
                                    bodyText = "\(templates[i]["body"] ?? "")"
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Antwort")
                            .font(.system(size: 12))
                            .foregroundStyle(Brand.muted)
                        TextEditor(text: $bodyText)
                            .frame(minHeight: 120)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Brand.muted.opacity(0.4))
                            )
                    }

                    Toggle("Interne Notiz", isOn: $internalNote)
                        .tint(Brand.accent)
                    Toggle("Danach schließen", isOn: $closeAfter)
                        .tint(Brand.accent)

                    Button {
                        Task { await send() }
                    } label: {
                        if sending {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Label("Senden", systemImage: "paperplane")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                    .disabled(sending
                              || bodyText.trimmingCharacters(
                                in: .whitespaces).count < 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("#\(d["id"] ?? ticketId)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private var metaLine: String {
        var parts = ["#\(d["id"] ?? ticketId)", "\(user["name"] ?? "")"]
        let server = "\(d["server"] ?? "")"
        if !server.isEmpty { parts.append(server) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    private func messageBox(_ m: [String: Any]) -> some View {
        let isInternal = m["internal"] as? Bool ?? false
        let base = "\(m["name"] ?? "") · \(m["at"] ?? "")"
        let head = isInternal ? base + " · intern" : base
        VStack(alignment: .leading, spacing: 4) {
            Text(head)
                .font(.system(size: 11))
                .foregroundStyle(Brand.muted)
            Text("\(m["body"] ?? "")")
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(isInternal
                      ? Brand.warning.opacity(0.08)
                      : Brand.cardAlt)
        )
        .overlay {
            if isInternal {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Brand.warning, lineWidth: 1)
            }
        }
    }

    private func chip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Brand.cardAlt, in: Capsule())
                .foregroundStyle(Brand.text)
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/team/tickets/\(ticketId)")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func aiDraft() async {
        do {
            let r = try await session.api.post(
                "/team/tickets/\(ticketId)/draft", body: [:])
            bodyText = "\(r.data["draft"] ?? "")"
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func send() async {
        let v = bodyText.trimmingCharacters(in: .whitespaces)
        guard v.count >= 2, !sending else { return }
        sending = true
        do {
            let r = try await session.api.post(
                "/team/tickets/\(ticketId)/reply",
                body: ["body": v, "internal": internalNote,
                       "close": closeAfter])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            bodyText = ""
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        sending = false
    }
}

// ── Team-Server suchen – GET /team/servers, POST .../power ──────────────────

struct TeamServersView: View {
    @EnvironmentObject var session: Session

    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField("Name, Kunde oder E-Mail", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await load() } }
                Button {
                    Task { await load() }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)

            if let err, items.isEmpty && !loading {
                FailureView(message: err) { Task { await load() } }
            } else if loading && items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    if items.isEmpty {
                        EmptyBox(icon: "magnifyingglass",
                                 text: "Nichts gefunden.")
                            .padding(.top, 40)
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(items.indices, id: \.self) { i in
                                    row(items[i])
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .scrollIndicators(.hidden)
                .refreshable { await load() }
            }
        }
        .navigationTitle("Server")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if items.isEmpty && err == nil { Task { await load() } } }
    }

    private func row(_ s: [String: Any]) -> some View {
        let paused = s["paused"] as? Bool ?? false
        let running = s["state"] as? String == "running"
        let color = paused ? Brand.error
                  : running ? Brand.success
                  : Brand.muted
        var parts = ["\(s["user"] ?? "?")", "\(s["game"] ?? "")",
                     "\(s["node"] ?? "")"]
        if paused { parts.append("pausiert") }
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")

        return Button {
            powerSheet(s)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "server.rack")
                    .foregroundStyle(color)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s["name"] ?? "")")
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
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func powerSheet(_ s: [String: Any]) {
        guard let sid = (s["id"] as? NSNumber)?.intValue else { return }
        let alert = UIAlertController(
            title: "\(s["name"] ?? "")",
            message: "\(s["user"] ?? "")",
            preferredStyle: .actionSheet)
        let actions: [(String, String, Bool)] = [
            ("start", "Starten", false),
            ("restart", "Neustarten", false),
            ("stop", "Stoppen", true),
            ("kill", "Hart stoppen", true)
        ]
        for (sig, label, danger) in actions {
            alert.addAction(UIAlertAction(title: label,
                                          style: danger ? .destructive : .default) { _ in
                Task { await power(sid: sid, signal: sig) }
            })
        }
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
        topViewController()?.present(alert, animated: true)
    }

    private func power(sid: Int, signal: String) async {
        do {
            let r = try await session.api.post(
                "/team/servers/\(sid)/power", body: ["signal": signal])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func load() async {
        loading = true
        err = nil
        let q = query.trimmingCharacters(in: .whitespaces)
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        do {
            let r = try await session.api.get("/team/servers?q=\(q)")
            items = (r.data["items"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Hilfs-Views ─────────────────────────────────────────────────────────────

/// Chip-Reihe mit Umbruch (Wrap wie Flutter `Wrap`).
struct FlowRow<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 120), spacing: spacing)],
            alignment: .leading,
            spacing: spacing) {
            content()
        }
    }
}
