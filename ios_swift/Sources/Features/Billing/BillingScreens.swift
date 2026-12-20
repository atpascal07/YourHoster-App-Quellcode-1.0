import SwiftUI
import UIKit

// ── Finanzen-Tab – GET /billing + GET /wallet ───────────────────────────────

private func billingStatusColor(_ s: String) -> Color {
    switch s {
    case "active": return Brand.success
    case "suspended": return Brand.error
    case "cancelled": return Brand.warning
    case "provisioning", "frozen": return Brand.accent
    default: return Brand.muted
    }
}

struct BillingView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var d: [String: Any] = [:]
    @State private var wallet: [String: Any]?
    @State private var loading = true
    @State private var err: String?

    private var subs: [[String: Any]] {
        (d["subscriptions"] as? [[String: Any]]) ?? []
    }
    private var invoices: [[String: Any]] {
        (d["invoices"] as? [[String: Any]]) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Finanzen")
                        .font(.system(size: 32, weight: .heavy))
                    Text("Abos, Guthaben und Rechnungen")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.muted)

                    if let w = wallet {
                        CardBox {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Guthaben")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                Text("\(w["balance"] ?? "")")
                                    .font(.system(size: 30, weight: .heavy))
                                HStack(spacing: 8) {
                                    Button {
                                        router.billingPath.append(.wallet)
                                    } label: {
                                        Label("Aufladen", systemImage: "plus")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Brand.accent)
                                    Button {
                                        router.billingPath.append(.wallet)
                                    } label: {
                                        Text("Gutscheine & Freunde")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }

                    SectionTitle("Abos")
                    if subs.isEmpty {
                        CardBox {
                            EmptyBox(icon: "creditcard",
                                     text: "Noch keine Abos.")
                        }
                    } else {
                        ForEach(subs.indices, id: \.self) { i in
                            subCard(subs[i])
                        }
                    }

                    SectionTitle("Rechnungen")
                    if invoices.isEmpty {
                        CardBox {
                            EmptyBox(icon: "doc.plaintext",
                                     text: "Noch keine Rechnungen.")
                        }
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(invoices.indices, id: \.self) { i in
                                    invoiceRow(invoices[i])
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
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    router.billingPath.append(.shop)
                } label: {
                    Image(systemName: "plus.circle")
                }
                .foregroundStyle(Brand.accentText)
            }
        }
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func subCard(_ s: [String: Any]) -> some View {
        let status = "\(s["status"] ?? "")"
        let manageable = ["active", "suspended", "frozen", "cancelled"]
            .contains(status)
        let cancelled = status == "cancelled"
        let test = s["test"] as? Bool ?? false

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s["server"] ?? "")")
                        .font(.system(size: 16, weight: .bold))
                    let plan = "\(s["plan"] ?? "")"
                    if !plan.isEmpty {
                        Text(plan)
                            .font(.system(size: 13))
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                Text("\(s["status_label"] ?? "")")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(billingStatusColor(status))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(billingStatusColor(status).opacity(0.15),
                                in: Capsule())
            }
            HStack(spacing: 0) {
                statColumn(cancelled ? "Läuft bis" : "Bezahlt bis",
                           "\(s["paid_until"] ?? "–")")
                statColumn("Monatlich", "\(s["monthly"] ?? "")")
            }
            if manageable {
                Button {
                    router.billingPath.append(.manage("\(s["id"] ?? "")"))
                } label: {
                    Label(test ? "Server behalten" : "Verwalten",
                          systemImage: "gearshape")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
            }
            if status == "suspended" {
                Button {
                    payMissing()
                } label: {
                    Text("Zahlung prüfen")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            if status == "frozen" {
                Text("Eingefroren · \(s["frozen_left"] ?? "") Restlaufzeit gespeichert")
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                Button {
                    Task { await unfreeze(s) }
                } label: {
                    Label("Wieder starten", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
            }
        }
        .padding(16)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func statColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Brand.muted)
            Text(value)
                .font(.system(size: 18, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func invoiceRow(_ inv: [String: Any]) -> some View {
        let free = inv["free"] as? Bool ?? false
        return Button {
            Task { await openInvoice(inv) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "doc.plaintext")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(inv["number"] ?? "")")
                        .font(.system(size: 16))
                        .foregroundStyle(Brand.text)
                    Text("\(inv["date"] ?? "")")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Spacer()
                Text(free ? "Kostenlos" : "\(inv["amount"] ?? "")")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Brand.text)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func payMissing() {
        let text = "PayPal konnte die letzte Monatszahlung nicht abbuchen. "
            + "Prüf in PayPal unter „Automatische Zahlungen“, ob das "
            + "Zahlungsmittel noch stimmt. Sobald PayPal zahlt, läuft dein "
            + "Server wieder von selbst."
        let payPalURL = "https://www.paypal.com/myaccount/autopay/"
        let alert = UIAlertController(title: "Zahlung fehlt", message: text,
                                      preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "PayPal öffnen", style: .default) { _ in
            if let u = URL(string: payPalURL) {
                UIApplication.shared.open(u)
            }
        })
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel))
        topViewController()?.present(alert, animated: true)
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let api = session.api
            let r = try await api.get("/billing")
            d = r.data as? [String: Any] ?? [:]
            wallet = (try? await api.get("/wallet"))?.data as? [String: Any]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func unfreeze(_ s: [String: Any]) async {
        guard let sid = (s["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api.post(
                "/billing/\(sid)/unfreeze", body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func openInvoice(_ inv: [String: Any]) async {
        guard let iid = (inv["id"] as? NSNumber)?.intValue else { return }
        do {
            let r = try await session.api.get("/invoices/\(iid)/link")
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
}

// ── Guthaben – GET /wallet, POST /wallet/topup|giftcard|wallet-redeem ───────

struct WalletView: View {
    @EnvironmentObject var session: Session

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var canPay: Bool {
        (d["paypal"] as? Bool ?? false) || (d["stripe"] as? Bool ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err {
                    FailureView(message: err) { Task { await load() } }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Abos mit Guthaben zahlen, Gutscheine, Freunde einladen.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    CardBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Dein Guthaben")
                                .font(.system(size: 12))
                                .foregroundStyle(Brand.muted)
                            Text("\(d["balance"] ?? "")")
                                .font(.system(size: 34, weight: .heavy))
                            if canPay {
                                let amounts = (d["amounts"] as? [String])
                                    ?? (d["amounts"] as? [Int])?.map(String.init)
                                    ?? []
                                FlowChips(items: amounts.map { "\($0) €" },
                                          onTap: { i in
                                    Task {
                                        await start(kind: "topup",
                                                    v: ["amount": amounts[i]])
                                    }
                                })
                                Button {
                                    Task { await otherAmount() }
                                } label: {
                                    Text("Anderer Betrag")
                                        .font(.system(size: 13, weight: .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                }
                                .buttonStyle(.bordered)
                                .tint(Brand.cardAlt)
                                .foregroundStyle(Brand.text)
                            } else {
                                Text("Aufladen ist gerade nicht möglich.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Brand.muted)
                            }
                        }
                    }

                    CardBox(padding: EdgeInsets()) {
                        VStack(spacing: 0) {
                            row("star", "Gutschein einlösen",
                                "Code von einer Gutscheinkarte") {
                                Task { await redeem() }
                            }
                            if canPay {
                                row("gift", "Gutschein verschenken",
                                    "Guthaben für den Server eines Freundes") {
                                    Task { await gift() }
                                }
                            }
                        }
                    }

                    SectionTitle("Freunde einladen")
                    CardBox {
                        VStack(alignment: .leading, spacing: 10) {
                            let ref = d["ref"] as? [String: Any] ?? [:]
                            Text(refInfoLine(ref))
                                .font(.system(size: 13))
                                .foregroundStyle(Brand.muted)
                            Text("\(ref["link"] ?? "")")
                                .font(.system(size: 12).monospaced())
                            HStack(spacing: 8) {
                                Button {
                                    copy("\(ref["link"] ?? "")")
                                } label: {
                                    Label("Teilen", systemImage: "paperplane")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                                Button {
                                    copy("\(ref["link"] ?? "")")
                                } label: {
                                    Label("Kopieren", systemImage: "doc.on.doc")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                            HStack(spacing: 0) {
                                WalletStat("Registriert",
                                          "\(ref["count"] ?? 0)")
                                WalletStat("Verdient",
                                          "\(ref["earned"] ?? "")")
                            }
                        }
                    }

                    let cards = (d["cards"] as? [[String: Any]]) ?? []
                    if !cards.isEmpty {
                        SectionTitle("Deine Gutscheine")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(cards.indices, id: \.self) { i in
                                    cardRow(cards[i])
                                }
                            }
                        }
                    }

                    SectionTitle("Verlauf")
                    let history = (d["history"] as? [[String: Any]]) ?? []
                    if history.isEmpty {
                        CardBox {
                            EmptyBox(icon: "creditcard",
                                     text: "Noch keine Bewegungen. Lade auf, löst einen Gutschein ein oder lad Freunde ein.")
                        }
                    } else {
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(history.indices, id: \.self) { i in
                                    historyRow(history[i])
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
        .navigationTitle("Guthaben")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func refInfoLine(_ ref: [String: Any]) -> String {
        if ref["has_bonus"] as? Bool == true {
            return "Dein Freund bekommt \(ref["welcome"] ?? ""), du \(ref["bonus"] ?? ""), sobald er einen Server bezahlt."
        }
        return "Teile deinen Link."
    }

    private func row(_ icon: String, _ title: String, _ sub: String,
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

    private func cardRow(_ c: [String: Any]) -> some View {
        let open = c["open"] as? Bool ?? false
        let sub = open ? "\(c["amount"] ?? "") · gültig bis \(c["until"] ?? "")"
                       : "\(c["amount"] ?? "") · eingelöst"
        return Button {
            copy("\(c["code"] ?? "")")
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "star")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(c["code"] ?? "")")
                        .font(.system(size: 15).monospaced())
                        .foregroundStyle(Brand.text)
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Spacer()
                if open {
                    Image(systemName: "doc.on.doc")
                        .imageScale(.large)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .opacity(open ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!open)
    }

    private func historyRow(_ t: [String: Any]) -> some View {
        let plus = t["plus"] as? Bool ?? false
        let note = "\(t["note"] ?? "")"
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(t["label"] ?? "")")
                    .font(.system(size: 16))
                    .foregroundStyle(Brand.text)
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Text("\(t["date"] ?? "")")
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
            }
            Spacer()
            Text("\(t["amount"] ?? "")")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(plus ? Brand.success : Brand.text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        ToastCenter.shared.show("Kopiert")
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/wallet")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    /// Zahlungsmittel-Wahl wie `via()` der Flutter-App.
    private func via() async -> String? {
        let paypal = d["paypal"] as? Bool ?? false
        let stripe = d["stripe"] as? Bool ?? false
        if paypal && !stripe { return "paypal" }
        if stripe && !paypal { return "stripe" }
        if !paypal && !stripe { return nil }
        return await withCheckedContinuation { cont in
            let alert = UIAlertController(title: "Wie möchtest du zahlen?",
                                          message: nil,
                                          preferredStyle: .actionSheet)
            alert.addAction(UIAlertAction(title: "PayPal", style: .default) { _ in
                cont.resume(returning: "paypal")
            })
            alert.addAction(UIAlertAction(title: "Karte, Apple Pay, EPS …",
                                          style: .default) { _ in
                cont.resume(returning: "stripe")
            })
            alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in
                cont.resume(returning: nil)
            })
            topViewController()?.present(alert, animated: true)
        }
    }

    private func start(kind: String, v: [String: Any]) async {
        guard let how = await via() else { return }
        do {
            var body = v
            body["via"] = how
            let r = try await session.api.post("/wallet/\(kind)", body: body)
            if let urlStr = r.data["url"] as? String,
               let u = URL(string: urlStr) {
                _ = await UIApplication.shared.open(u)
            }
            await withCheckedContinuation { (cont: CheckedContinuation<Void,
                                                    Never>) in
                let alert = UIAlertController(
                    title: "Bezahlung im Browser",
                    message: "Schließ die Zahlung im Browser ab und komm dann zurück. Das Guthaben ist danach sofort da.",
                    preferredStyle: .actionSheet)
                alert.addAction(UIAlertAction(title: "Fertig, aktualisieren",
                                              style: .default) { _ in
                    cont.resume()
                })
                alert.addAction(UIAlertAction(title: "Abbrechen",
                                              style: .cancel) { _ in
                    cont.resume()
                })
                topViewController()?.present(alert, animated: true)
            }
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func otherAmount() async {
        guard await formSheet(
            title: "Guthaben aufladen",
            text: "Mindestens \(d["min"] ?? "") €.",
            fields: [
                SheetField(name: "amount", label: "Betrag in €",
                           kind: .number, value: "10")
            ],
            button: "Weiter",
            submit: { v in
                await self.startReturn(v, kind: "topup")
                return nil
            }
        ) != nil else { return }
    }

    private func redeem() async {
        guard await formSheet(
            title: "Gutschein einlösen",
            fields: [SheetField(name: "code", label: "Code")],
            button: "Einlösen",
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/wallet-redeem",
                        body: ["code": v["code"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func gift() async {
        guard await formSheet(
            title: "Gutschein verschenken",
            text: "Du bekommst den Code per E-Mail, auf Wunsch geht er auch direkt an deinen Freund.",
            fields: [
                SheetField(name: "amount", label: "Wert in €",
                           kind: .number, value: "25"),
                SheetField(name: "recipient",
                           label: "E-Mail des Freundes (optional)",
                           kind: .email),
                SheetField(name: "message", label: "Nachricht (optional)")
            ],
            button: "Weiter",
            submit: { v in
                await self.startReturn(v, kind: "giftcard")
                return nil
            }
        ) != nil else { return }
        await load()
    }

    private func startReturn(_ v: [String: Any], kind: String) async {
        let amount = Double("\(v["amount"] ?? "0")"
            .replacingOccurrences(of: ",", with: ".")) ?? 0
        var body: [String: Any] = ["amount": amount]
        if kind == "giftcard" {
            let recipient = (v["recipient"] as? String) ?? ""
            let message = (v["message"] as? String) ?? ""
            body["recipient"] = recipient.isEmpty ? NSNull() : recipient
            body["message"] = message.isEmpty ? NSNull() : message
        }
        await start(kind: kind, v: body)
    }
}

private struct WalletStat: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Brand.muted)
            Text(value)
                .font(.system(size: 18, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Einfache Chip-Reihe (Wrap) für Betragsauswahl.
private struct FlowChips: View {
    let items: [String]
    let onTap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(chunks, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Button {
                            if let i = items.firstIndex(of: item) {
                                onTap(i)
                            }
                        } label: {
                            Text(item)
                                .font(.system(size: 13, weight: .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Brand.cardAlt, in: Capsule())
                                .foregroundStyle(Brand.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// Zweizeilige Reihung wie Flutter `Wrap` (vereinfacht: max 3 pro Reihe).
    private var chunks: [[String]] {
        stride(from: 0, to: items.count, by: 3).map {
            Array(items[$0..<min($0 + 3, items.count)])
        }
    }
}

// ── Abo verwalten – GET /plans/{id}, Settings/Pay/Cancel/Freeze … ──────────

struct ManageView: View {
    let subId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var payLabel: [String: String] {
        ["paypal": "PayPal", "credit": "Guthaben",
         "free": "Kostenlos", "test": "Testserver"]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    let payment = "\(d["payment"] ?? "")"
                    let cancelled = d["cancelled"] as? Bool ?? false

                    Text("\(d["plan"] ?? "") · \(payLabel[payment] ?? payment)")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    CardBox {
                        HStack(spacing: 0) {
                            stat(cancelled ? "Läuft bis" : "Bezahlt bis",
                                 "\(d["paid_until"] ?? "–")")
                            stat(d["yearly"] as? Bool == true
                                 ? "Pro Jahr" : "Pro Monat",
                                 "\(d["price"] ?? "")")
                        }
                    }

                    if payment == "credit" && !cancelled {
                        SectionTitle("Zahlung mit Guthaben")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                Toggle(isOn: Binding(
                                    get: { d["auto_renew"] as? Bool ?? false },
                                    set: { v in
                                        Task { await call("settings",
                                                          method: "PUT",
                                                          payload:
                                                            ["auto_renew": v]) }
                                    }
                                )) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Automatisch verlängern")
                                            .font(.system(size: 16))
                                        Text("Einen Tag vor Ablauf aus dem Guthaben")
                                            .font(.system(size: 12))
                                            .foregroundStyle(Brand.muted)
                                    }
                                }
                                .tint(Brand.accent)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                if d["can_pay_now"] as? Bool == true {
                                    Button {
                                        Task { await call("pay-now",
                                                          method: "POST") }
                                    } label: {
                                        Text("Jetzt \(d["price"] ?? "") zahlen")
                                            .font(.system(size: 16,
                                                          weight: .semibold))
                                            .frame(maxWidth: .infinity,
                                                   alignment: .leading)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 12)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if d["can_to_credit"] as? Bool == true {
                        SectionTitle("Lieber mit Guthaben zahlen")
                        CardBox {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("PayPal bucht nichts mehr ab. Deine bezahlte Zeit bleibt, danach verlängert sich das Abo aus deinem Guthaben.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Brand.muted)
                                Button {
                                    Task { await toCredit() }
                                } label: {
                                    Text("Auf Guthaben umstellen")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                            }
                        }
                    }

                    let addons = (d["addons"] as? [[String: Any]]) ?? []
                    if !addons.isEmpty {
                        SectionTitle("Extras")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                ForEach(addons.indices, id: \.self) { i in
                                    addonRow(addons[i])
                                }
                            }
                        }
                    }

                    if !cancelled && payment != "test" {
                        SectionTitle("Paket")
                        CardBox(padding: EdgeInsets()) {
                            Button {
                                router.billingPath.append(
                                    .changePlan(subId))
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "square.stack.3d.up")
                                        .foregroundStyle(Brand.text)
                                        .frame(width: 24)
                                    Text("Paket wechseln")
                                        .font(.system(size: 16,
                                                      weight: .semibold))
                                        .foregroundStyle(Brand.text)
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

                    if d["can_cancel"] as? Bool == true {
                        SectionTitle("Kündigen")
                        CardBox(padding: EdgeInsets()) {
                            VStack(spacing: 0) {
                                if d["can_freeze"] as? Bool == true {
                                    Button {
                                        Task { await freeze() }
                                    } label: {
                                        HStack(spacing: 14) {
                                            Image(systemName: "clock")
                                                .foregroundStyle(Brand.text)
                                                .frame(width: 24)
                                            VStack(alignment: .leading,
                                                   spacing: 2) {
                                                Text("Pause gefällig?")
                                                    .font(.system(size: 16))
                                                Text("Einfrieren: nichts wird abgebucht, Dateien bleiben")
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
                                let offer = "\(d["offer"] ?? "")"
                                if !offer.isEmpty {
                                    Button {
                                        Task { await call("offer",
                                                          method: "POST") }
                                    } label: {
                                        HStack(spacing: 14) {
                                            Image(systemName: "star.fill")
                                                .foregroundStyle(Brand.success)
                                                .frame(width: 24)
                                            VStack(alignment: .leading,
                                                   spacing: 2) {
                                                Text("\(offer) Guthaben als Dankeschön")
                                                    .font(.system(size: 16,
                                                                  weight: .semibold))
                                                Text("Bleib bei uns und wir schreiben es dir sofort gut")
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
                                Button {
                                    Task { await cancelSub() }
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: "xmark")
                                            .foregroundStyle(Brand.error)
                                            .frame(width: 24)
                                        Text("Abo kündigen")
                                            .font(.system(size: 16,
                                                          weight: .semibold))
                                            .foregroundStyle(Brand.error)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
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
        .navigationTitle("\(d["name"] ?? "Abo")")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Brand.muted)
            Text(value)
                .font(.system(size: 18, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addonRow(_ a: [String: Any]) -> some View {
        let qty = (a["qty"] as? NSNumber)?.intValue ?? 0
        var sub = "\(a["price"] ?? "") / Monat"
        if qty > 0 { sub += " · gebucht: \(qty)×" }
        return Button {
            Task { await editAddon(a) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "plus")
                    .foregroundStyle(Brand.text)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(a["label"] ?? "")")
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

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/plans/\(subId)")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func call(_ path: String, method: String,
                      payload: [String: Any] = [:]) async {
        do {
            let r: ApiResult
            if method == "PUT" {
                r = try await session.api.put("/plans/\(subId)/\(path)",
                                              body: payload)
            } else {
                r = try await session.api.post("/plans/\(subId)/\(path)",
                                               body: payload)
            }
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
            await load()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func toCredit() async {
        let yearlyDiscount = (d["yearly_discount"] as? NSNumber)?.intValue ?? 0
        var opts: [String: String] = ["1": "1 Monat"]
        if d["price_year"] != nil {
            opts["12"] = "12 Monate (−\(yearlyDiscount) %)"
        }
        guard await formSheet(
            title: "Auf Guthaben umstellen?",
            text: "PayPal bucht dieses Abo nicht mehr ab. Sorg dafür, dass du bis \(d["paid_until"] ?? "") genug Guthaben hast.",
            fields: [
                SheetField(name: "months", label: "Zahlen für",
                           kind: .select, value: "1", options: opts)
            ],
            button: "Umstellen",
            submit: { v in
                let months = Int((v["months"] as? String) ?? "1") ?? 1
                do {
                    _ = try await self.session.api.post(
                        "/plans/\(self.subId)/to-credit",
                        body: ["months": months])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func editAddon(_ a: [String: Any]) async {
        guard let aid = a["id"] else { return }
        let max = (a["max"] as? NSNumber)?.intValue ?? 0
        var opts: [String: String] = [:]
        for i in 0...max { opts["\(i)"] = "\(i)×" }
        let current = "\(a["qty"] ?? 0)"
        guard await formSheet(
            title: "\(a["label"] ?? "")",
            text: "Der Rest des aktuellen Zeitraums wird jetzt vom Guthaben abgezogen.",
            fields: [
                SheetField(name: "qty", label: "Anzahl", kind: .select,
                           value: opts[current] != nil ? current : "0",
                           options: opts)
            ],
            button: "Übernehmen",
            submit: { v in
                let qty = Int((v["qty"] as? String) ?? "0") ?? 0
                do {
                    _ = try await self.session.api.put(
                        "/plans/\(self.subId)/addon",
                        body: ["addon_id": aid, "qty": qty])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func freeze() async {
        guard await formSheet(
            title: "Server einfrieren?",
            text: "Der Server wird ausgeschaltet und es wird nichts abgebucht. Deine Dateien bleiben, die bezahlte Restzeit wird gespeichert.",
            fields: [
                SheetField(name: "password", label: "Dein Passwort",
                           kind: .password)
            ],
            button: "Einfrieren",
            danger: true,
            submit: { v in
                do {
                    _ = try await self.session.api.post(
                        "/billing/\(self.subId)/freeze",
                        body: ["password": v["password"] ?? ""])
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        await load()
    }

    private func cancelSub() async {
        let reasons = (d["reasons"] as? [String: String]) ?? [:]
        var opts = reasons
        if opts.isEmpty { opts = ["other": "Sonstiges"] }
        guard await formSheet(
            title: "„\(d["name"] ?? "")“ kündigen?",
            text: "Der Server läuft bis \(d["paid_until"] ?? "zum Ende des Zeitraums") weiter und wird danach abgeschaltet.",
            fields: [
                SheetField(name: "reason_key", label: "Warum kündigst du?",
                           kind: .select, value: "other", options: opts),
                SheetField(name: "reason",
                           label: "Sonst noch etwas? (optional)"),
                SheetField(name: "password", label: "Dein Passwort",
                           kind: .password)
            ],
            button: "Kündigen",
            danger: true,
            submit: { v in
                var body: [String: Any] = [
                    "reason_key": v["reason_key"] ?? "other",
                    "password": v["password"] ?? ""
                ]
                let reason = (v["reason"] as? String) ?? ""
                body["reason"] = reason.isEmpty ? NSNull() : reason
                do {
                    _ = try await self.session.api.post(
                        "/billing/\(self.subId)/cancel", body: body)
                    return nil
                } catch let e as ApiError { return e.message }
                catch { return "Etwas ist schiefgelaufen." }
            }
        ) != nil else { return }
        // Flutter: context.pop() nach erfolgreichem Kündigen.
        dismiss()
    }
}
