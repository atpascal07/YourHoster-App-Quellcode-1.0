import SwiftUI
import UIKit

// ── Support-Tab – Ticketliste (`GET /tickets`) ──────────────────────────────

func ticketPill(_ status: String, _ label: String) -> some View {
    let color: Color = status == "answered" ? Brand.accent
                     : status == "closed" ? Brand.muted
                     : Brand.warning
    return Text(label)
        .scaledFont(11, weight: .bold)
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
}

struct SupportView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var tickets: [[String: Any]] = []
    @State private var availability: [String: Any]?
    @State private var loading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, tickets.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                        .frame(minHeight: 300)
                } else if loading && tickets.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Support")
                        .scaledFont(32, weight: .heavy)
                    Text("Wir antworten meist innerhalb weniger Stunden.")
                        .scaledFont(16)
                        .foregroundStyle(Brand.muted)

                    if let av = availability {
                        CardBox {
                            HStack(spacing: 10) {
                                Image(systemName: av["online"] as? Bool == true
                                      ? "checkmark.circle"
                                      : "clock")
                                    .foregroundStyle(
                                        av["online"] as? Bool == true
                                        ? Brand.success : Brand.warning)
                                Text("\(jsonStr(av["text"]))")
                                    .scaledFont(15)
                            }
                        }
                    }

                    if tickets.isEmpty {
                        CardBox {
                            VStack(spacing: 14) {
                                EmptyBox(icon: "person.2",
                                         text: "Noch keine Tickets. Wenn etwas nicht klappt, schreib uns.")
                                Button {
                                    router.supportPath.append(
                                        .ticketNew(serverId: nil))
                                } label: {
                                    Label("Ticket erstellen",
                                          systemImage: "plus")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                            }
                        }
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(tickets.indices, id: \.self) { i in
                                    ticketRow(tickets[i])
                                }
                            }
                        }
                    }

                    SectionTitle("Selbst nachlesen")
                    CardBox(padding: EdgeInsets()) {
                        Button {
                            router.supportPath.append(.help)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "doc.text")
                                    .foregroundStyle(Brand.text)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Hilfe-Center")
                                        .scaledFont(16, weight: .semibold)
                                        .foregroundStyle(Brand.text)
                                    Text("Anleitungen und häufige Fragen")
                                        .scaledFont(12)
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
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    router.supportPath.append(.ticketNew(serverId: nil))
                } label: {
                    Image(systemName: "plus.circle")
                }
                .foregroundStyle(Brand.accentText)
            }
        }
        .onAppear { if tickets.isEmpty && err == nil { Task { await load() } } }
    }

    private func ticketRow(_ t: [String: Any]) -> some View {
        let server = "\(jsonStr(t["server"]))"
        var parts = ["#\(jsonStr(t["id"]))"]
        if !server.isEmpty { parts.append(server) }
        parts.append("\(jsonStr(t["last_reply"]))")
        let sub = parts.filter { !$0.isEmpty }.joined(separator: " · ")

        return Button {
            router.supportPath.append(.ticket("\(jsonStr(t["id"]))"))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "envelope")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(jsonStr(t["subject"]))")
                        .scaledFont(16)
                        .foregroundStyle(Brand.text)
                        .lineLimit(1)
                    Text(sub)
                        .scaledFont(12)
                        .foregroundStyle(Brand.muted)
                        .lineLimit(1)
                }
                Spacer()
                ticketPill("\(jsonStr(t["status"]))",
                           "\(jsonStr(t["status_label"]))")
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
            let r = try await session.api.get("/tickets")
            tickets = (r.data["tickets"] as? [[String: Any]]) ?? []
            availability = r.data["availability"] as? [String: Any]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Ticket-Detail – GET /tickets/{id}, /reply, /rate, /close ────────────────

struct TicketView: View {
    let ticketId: String
    @EnvironmentObject var session: Session

    @State private var t: [String: Any] = [:]
    @State private var loading = true
    @State private var sending = false
    @State private var err: String?
    @State private var reply = ""

    private var closed: Bool { t["status"] as? String == "closed" }

    private var metaLine: String {
        var parts = ["#\(t["id"] ?? ticketId)"]
        let server = "\(jsonStr(t["server"]))"
        if !server.isEmpty { parts.append(server) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            if let err, t.isEmpty && !loading {
                FailureView(message: err) { Task { await load() } }
            } else if loading && t.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("\(jsonStr(t["subject"]))")
                            .scaledFont(22, weight: .heavy)
                        HStack(spacing: 8) {
                            Text(metaLine)
                                .scaledFont(12)
                                .foregroundStyle(Brand.muted)
                            ticketPill("\(jsonStr(t["status"]))",
                                       "\(jsonStr(t["status_label"]))")
                        }

                        let messages = (t["messages"] as? [[String: Any]])
                            ?? []
                        ForEach(messages.indices, id: \.self) { i in
                            messageBubble(messages[i])
                        }

                        if t["can_rate"] as? Bool == true {
                            CardBox {
                                VStack(spacing: 12) {
                                    Text("War die Hilfe gut?")
                                        .scaledFont(19, weight: .bold)
                                    HStack(spacing: 8) {
                                        Button {
                                            Task { await rate(true) }
                                        } label: {
                                            Label("Ja",
                                                  systemImage: "hand.thumbsup")
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(Brand.accent)
                                        Button {
                                            Task { await rate(false) }
                                        } label: {
                                            Label("Nein",
                                                  systemImage: "hand.thumbsdown")
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                }
                            }
                        } else if t["rating"] != nil {
                            let r = (t["rating"] as? NSNumber)?.intValue ?? 0
                            Text(r > 0
                                 ? "Danke für deine Bewertung!"
                                 : "Danke für dein Feedback, wir schauen uns das an.")
                                .scaledFont(13)
                                .foregroundStyle(Brand.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 4)
                        }

                        Button {
                            Task { await closeToggle() }
                        } label: {
                            Text(closed ? "Ticket wieder öffnen"
                                        : "Ticket schließen")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)

                replyBar
            }
        }
        .navigationTitle("#\(t["id"] ?? ticketId)")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .onAppear { if t.isEmpty && err == nil { Task { await load() } } }
    }

    private var replyBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(
                closed ? "Antworten öffnet das Ticket wieder"
                       : "Antwort schreiben …",
                text: $reply,
                axis: .vertical
            )
            .lineLimit(1...4)
            .textFieldStyle(.roundedBorder)
            .onChange(of: reply) { nv in
                if nv.count > 10000 { reply = String(nv.prefix(10000)) }
            }
            Button {
                Task { await send() }
            } label: {
                if sending {
                    ProgressView()
                        .frame(width: 34, height: 34)
                } else {
                    Image(systemName: "paperplane.fill")
                        .frame(width: 34, height: 34)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .disabled(sending
                      || reply.trimmingCharacters(in: .whitespaces).count < 2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Brand.cardAlt)
    }

    private func messageBubble(_ m: [String: Any]) -> some View {
        let staff = m["staff"] as? Bool ?? false
        return HStack {
            if staff { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(jsonStr(m["author"])) · \(jsonStr(m["date"]))")
                    .scaledFont(11)
                    .foregroundStyle(staff ? Brand.muted
                                       : Color.white.opacity(0.8))
                Text("\(jsonStr(m["body"]))")
                    .scaledFont(15)
                    .foregroundStyle(staff ? Brand.text : Color.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(staff ? Brand.cardAlt : Brand.accent)
            )
            .frame(maxWidth: UIScreen.main.bounds.width * 0.82,
                   alignment: staff ? .leading : .trailing)
            if !staff { Spacer(minLength: 40) }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/tickets/\(ticketId)")
            t = r.data["ticket"] as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func send() async {
        let v = reply.trimmingCharacters(in: .whitespaces)
        guard v.count >= 2, !sending else { return }
        sending = true
        do {
            _ = try await session.api.post("/tickets/\(ticketId)/reply",
                                           body: ["body": v])
            reply = ""
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        sending = false
    }

    private func rate(_ good: Bool) async {
        if good {
            do {
                let r = try await session.api.post(
                    "/tickets/\(ticketId)/rate", body: ["rating": 1])
                ToastCenter.shared.show(
                    (r.data["message"] as? String) ?? "Danke!")
                await load()
            } catch let e as ApiError {
                ToastCenter.shared.show(e.message, error: true)
            } catch {
                ToastCenter.shared.show("Etwas ist schiefgelaufen.",
                                        error: true)
            }
            return
        }
        guard await formSheet(
            title: "Was können wir besser machen?",
            fields: [
                SheetField(name: "rating_comment",
                           label: "Dein Feedback (optional)")
            ],
            button: "Senden",
            submit: { v in
                let comment = ((v["rating_comment"] as? String) ?? "")
                do {
                    _ = try await self.session.api.post(
                        "/tickets/\(self.ticketId)/rate",
                        body: ["rating": -1,
                               "rating_comment": comment.isEmpty
                                ? NSNull() : comment])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func closeToggle() async {
        do {
            let r = try await session.api.post(
                "/tickets/\(ticketId)/close", body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Neues Ticket – GET /tickets (Kategorien+Server), POST /tickets ──────────

struct NewTicketView: View {
    let serverId: String?
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var categories: [[String: Any]] = []
    @State private var servers: [[String: Any]] = []
    @State private var loading = true
    @State private var sending = false
    @State private var err: String?
    @State private var subject = ""
    @State private var category = ""
    @State private var selectedServer: String?
    @State private var messageText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err {
                    FailureView(message: err) { Task { await load() } }
                } else if loading {
                    ProgressView()
                        .frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Beschreib kurz, was nicht klappt.")
                        .scaledFont(14)
                        .foregroundStyle(Brand.muted)

                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Betreff")
                                    .scaledFont(12)
                                    .foregroundStyle(Brand.muted)
                                TextField("Worum geht es?", text: $subject)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: subject) { nv in
                                        if nv.count > 150 {
                                            subject = String(nv.prefix(150))
                                        }
                                    }
                            }
                            Picker("Thema", selection: $category) {
                                ForEach(categories.indices, id: \.self) { i in
                                    Text("\(jsonStr(categories[i]["label"]))")
                                        .tag("\(jsonStr(categories[i]["key"]))")
                                }
                            }
                            if !servers.isEmpty {
                                Picker("Server (optional)",
                                       selection: $selectedServer) {
                                    Text("Kein bestimmter Server")
                                        .tag(String?.none)
                                    ForEach(servers.indices, id: \.self) { i in
                                        Text("\(jsonStr(servers[i]["name"]))")
                                            .tag("\(jsonStr(servers[i]["id"]))" as String?)
                                    }
                                }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Nachricht")
                                    .scaledFont(12)
                                    .foregroundStyle(Brand.muted)
                                TextEditor(text: $messageText)
                                    .frame(minHeight: 110)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Brand.muted.opacity(0.4))
                                    )
                                Text("\(messageText.count) / 10000")
                                    .font(.caption2)
                                    .foregroundStyle(Brand.muted)
                                    .frame(maxWidth: .infinity,
                                           alignment: .trailing)
                                    .onChange(of: messageText) { nv in
                                        if nv.count > 10000 {
                                            messageText = String(nv.prefix(10000))
                                        }
                                    }
                            }
                            Button {
                                Task { await send() }
                            } label: {
                                if sending {
                                    ProgressView()
                                        .frame(maxWidth: .infinity)
                                } else {
                                    Label("Absenden", systemImage: "paperplane")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(sending
                                      || subject.trimmingCharacters(
                                        in: .whitespaces).isEmpty
                                      || messageText.trimmingCharacters(
                                        in: .whitespaces).isEmpty)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Neues Ticket")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if categories.isEmpty && err == nil { Task { await load() } } }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/tickets")
            categories = (r.data["categories"] as? [[String: Any]]) ?? []
            servers = (r.data["servers"] as? [[String: Any]]) ?? []
            initDefaults()
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func initDefaults() {
        category = serverId != nil ? "technical" : "general"
        if !categories.isEmpty
            && !categories.contains(where: { "\(jsonStr($0["key"]))" == category }) {
            category = "\(jsonStr(categories[0]["key"]))"
        }
    }

    private func send() async {
        guard !sending else { return }
        sending = true
        var bodyDict: [String: Any] = [
            "subject": subject.trimmingCharacters(in: .whitespaces),
            "category": category,
            "body": messageText.trimmingCharacters(in: .whitespaces)
        ]
        if let sid = selectedServer {
            bodyDict["server_id"] = sid
        } else {
            bodyDict["server_id"] = NSNull()
        }
        do {
            let r = try await session.api.post("/tickets", body: bodyDict)
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            // Flutter: context.pop(); context.push('/support/ticket/{id}')
            if router.supportPath.last == .ticketNew(serverId: serverId) {
                router.supportPath.removeLast()
            }
            router.supportPath.append(.ticket("\(jsonStr(r.data["id"]))"))
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        sending = false
    }
}

// ── Hilfe-Center – GET /help?q= ─────────────────────────────────────────────

struct HelpView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var groups: [[String: Any]] = []
    @State private var loading = true
    @State private var err: String?
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Anleitungen und häufige Fragen")
                    .scaledFont(14)
                    .foregroundStyle(Brand.muted)
                HStack(spacing: 10) {
                    TextField("Wobei brauchst du Hilfe?", text: $query)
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

                if let err, groups.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && groups.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity).padding(.top, 24)
                } else if groups.isEmpty {
                    EmptyBox(icon: "doc.text",
                             text: "Nichts gefunden. Schreib uns einfach ein Ticket.")
                    Button {
                        router.supportPath.append(.ticketNew(serverId: nil))
                    } label: {
                        Text("Ticket erstellen")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                } else {
                    ForEach(groups.indices, id: \.self) { gi in
                        groupView(groups[gi])
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Hilfe-Center")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if groups.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private func groupView(_ g: [String: Any]) -> some View {
        SectionTitle("\(jsonStr(g["category"]))")
        CardBox(padding: EdgeInsets()) {
            VStack(spacing: 0) {
                let articles = (g["articles"] as? [[String: Any]]) ?? []
                if articles.isEmpty {
                    HStack {
                        Text("Keine Artikel")
                            .scaledFont(15)
                            .foregroundStyle(Brand.muted)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                } else {
                    ForEach(articles.indices, id: \.self) { i in
                        articleRow(articles[i])
                    }
                }
            }
        }
    }

    private func articleRow(_ a: [String: Any]) -> some View {
        let excerpt = "\(jsonStr(a["excerpt"]))"
        return Button {
            router.supportPath.append(.helpArticle("\(jsonStr(a["id"]))"))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "doc.text")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(jsonStr(a["title"]))")
                        .scaledFont(16, weight: .semibold)
                        .foregroundStyle(Brand.text)
                    if !excerpt.isEmpty {
                        Text(excerpt)
                            .scaledFont(12)
                            .foregroundStyle(Brand.muted)
                            .lineLimit(2)
                    }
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
        let q = query.trimmingCharacters(in: .whitespaces)
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        do {
            let r = try await session.api
                .get("/help\(q.isEmpty ? "" : "?q=\(q)")")
            groups = (r.data["groups"] as? [[String: Any]]) ?? []
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}

// ── Hilfe-Artikel – GET /help/{id} ──────────────────────────────────────────

struct ArticleView: View {
    let articleId: String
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
                    ProgressView()
                        .frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("\(jsonStr(d["title"]))")
                        .scaledFont(22, weight: .heavy)
                    let excerpt = "\(jsonStr(d["excerpt"]))"
                    if !excerpt.isEmpty {
                        Text(excerpt)
                            .scaledFont(14)
                            .foregroundStyle(Brand.muted)
                    }
                    CardBox {
                        HtmlTextView(html: "\(jsonStr(d["html"]))")
                    }
                    Text("Noch Fragen?")
                        .scaledFont(13)
                        .foregroundStyle(Brand.muted)
                        .frame(maxWidth: .infinity)
                    Button {
                        router.supportPath.append(.ticketNew(serverId: nil))
                    } label: {
                        Text("Ticket erstellen")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Hilfe")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/help/\(articleId)")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }
}
