import SwiftUI
import UIKit

// ── Specs-/Zahlen-Helfer wie `_specs()`/`_de()` der Flutter-App ─────────────

private func deNum(_ v: Double, decimals: Int) -> String {
    guard decimals > 0 else { return "\(Int(v.rounded()))" }
    var s = String(format: "%.\(decimals)f", v)
        .replacingOccurrences(of: ".", with: ",")
    while s.hasSuffix("0") && s.contains(",") {
        s.removeLast()
        if s.hasSuffix(",") { s.removeLast(); break }
    }
    return s
}

func shopSpecs(_ p: [String: Any]) -> String {
    var parts: [String] = []
    if let m = p["memory"] as? NSNumber, m.intValue != 0 {
        parts.append("\(deNum(m.doubleValue / 1024, decimals: 1)) GB RAM")
    }
    if let c = p["cpu"] as? NSNumber, c.intValue != 0 {
        parts.append("\(deNum(c.doubleValue / 100, decimals: 1)) vCores")
    }
    if let dsk = p["disk"] as? NSNumber, dsk.intValue != 0 {
        parts.append("\(Int((dsk.doubleValue / 1024).rounded())) GB Speicher")
    }
    parts.append("\(p["backups"] ?? 0) Backups")
    parts.append("\(p["databases"] ?? 0) Datenbanken")
    return parts.joined(separator: " · ")
}

private func shopBadge(_ text: String, _ color: Color) -> some View {
    Text(text)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
}

// ── Shop – GET /shop ────────────────────────────────────────────────────────

struct ShopView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var blockers: [String] {
        ((d["blockers"] as? [Any]) ?? []).map { "\($0)" }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Monatlich, jederzeit kündbar. Mit PayPal oder Guthaben.")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    if !blockers.isEmpty {
                        blockerCard
                    }

                    if let test = d["test"] as? [String: Any],
                       blockers.isEmpty {
                        CardBox {
                            VStack(spacing: 6) {
                                Text("Erst testen: \(test["hours"] ?? "") Stunden gratis")
                                    .font(.system(size: 18, weight: .heavy))
                                Text("Ein \(test["name"] ?? "")-Server ohne Bezahlung. Danach mit Guthaben behalten oder einfach auslaufen lassen.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Brand.muted)
                                    .multilineTextAlignment(.center)
                                    .padding(.top, 4)
                                Button {
                                    router.pushShopPlan(
                                        .plan("\(test["plan"] ?? "")",
                                              test: true))
                                } label: {
                                    Label("Testserver starten",
                                          systemImage: "paperplane.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Brand.accent)
                                .padding(.top, 6)
                            }
                        }
                    }

                    let plans = (d["plans"] as? [[String: Any]]) ?? []
                    if plans.isEmpty {
                        EmptyBox(icon: "paperplane",
                                 text: "Gerade gibt es keine Pakete. Schau später nochmal vorbei.")
                    } else {
                        ForEach(plans.indices, id: \.self) { i in
                            planCard(plans[i])
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Server bestellen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private var blockerCard: some View {
        CardBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Brand.warning)
                    Text("Vor der ersten Bestellung")
                        .font(.system(size: 15, weight: .semibold))
                }
                if blockers.contains("verify") {
                    Text("Bestätige deine E-Mail-Adresse.")
                        .font(.system(size: 14))
                }
                if blockers.contains("billing") {
                    Text("Trag deine Rechnungsadresse ein.")
                        .font(.system(size: 14))
                }
                if blockers.contains("billing") {
                    Button {
                        router.pushAccount(.address)
                    } label: {
                        Text("Rechnungsadresse eintragen")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Brand.accent)
                }
                if blockers.contains("verify") {
                    Button {
                        Task { await sendVerify() }
                    } label: {
                        Text("Bestätigungslink senden")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder
    private func planCard(_ p: [String: Any]) -> some View {
        let freeLeft = (d["free_left"] as? NSNumber)?.intValue ?? 0
        let isFree = p["free"] as? Bool ?? false
        let disabled = !blockers.isEmpty
            || (isFree && freeLeft < 1)
            || (!isFree && !(d["paypal"] as? Bool ?? false)
                && !(d["credit"] as? Bool ?? false))
        let offer = "\(p["offer"] ?? "")"
        let first = "\(p["first"] ?? "")"
        let yearly = "\(p["yearly"] ?? "")"
        let description = "\(p["description"] ?? "")"

        CardBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(p["name"] ?? "")")
                            .font(.system(size: 17, weight: .bold))
                        if !description.isEmpty {
                            Text(description)
                                .font(.system(size: 13))
                                .foregroundStyle(Brand.muted)
                        }
                    }
                    Spacer()
                    if p["featured"] as? Bool == true {
                        shopBadge("Beliebt", Brand.accent)
                    }
                }
                HStack(alignment: .bottom, spacing: 4) {
                    Text("\(p["price"] ?? "")")
                        .font(.system(size: 34, weight: .heavy))
                    if !isFree {
                        Text("/ Monat")
                            .font(.system(size: 14))
                            .foregroundStyle(Brand.muted)
                            .padding(.bottom, 6)
                    }
                }
                if !offer.isEmpty {
                    let badge = offer + (first.isEmpty
                                         ? "" : " · erster Monat \(first)")
                    shopBadge(badge, Brand.success)
                }
                Text(shopSpecs(p))
                    .font(.system(size: 13))
                    .foregroundStyle(Brand.muted)
                    .lineSpacing(5)
                if !yearly.isEmpty {
                    Text("oder \(yearly) im Jahr mit Guthaben (−\(d["yearly_discount"] ?? "") %)")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
                Button {
                    router.pushShopPlan(
                        .plan("\(p["id"] ?? "")", test: false))
                } label: {
                    Text(isFree && freeLeft < 1
                         ? "Gratis-Server schon vergeben" : "Auswählen")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .disabled(disabled)
                .padding(.top, 4)
            }
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/shop")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func sendVerify() async {
        do {
            let r = try await session.api.post("/account/verify", body: [:])
            ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}

// ── Paket konfigurieren & bestellen – GET/POST /shop/{id} ───────────────────

struct PlanView: View {
    let planId: String
    let test: Bool
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter

    @State private var d: [String: Any] = [:]
    @State private var shop: [String: Any] = [:]
    @State private var loading = true
    @State private var busy = false
    @State private var err: String?

    @State private var name = ""
    @State private var coupon = ""
    @State private var eggId = ""
    @State private var nodeId = ""
    @State private var pay = ""
    @State private var terms = false
    @State private var couponMsg = ""
    @State private var couponOk = false
    @State private var first = ""
    @State private var monthly = ""
    @State private var envValues: [String: String] = [:]
    @State private var envOptions: [String: [String]] = [:]
    @State private var envOrder: [String] = []

    private var plan: [String: Any] { d["plan"] as? [String: Any] ?? [:] }
    private var games: [[String: Any]] {
        (d["games"] as? [[String: Any]]) ?? []
    }
    private var locations: [[String: Any]] {
        (d["locations"] as? [[String: Any]]) ?? []
    }
    private var credit: Bool { pay != "paypal" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else if locations.isEmpty {
                    EmptyBox(icon: "server.rack",
                             text: "Gerade ist an keinem Standort Platz für dieses Paket. Bitte melde dich beim Support.")
                        .padding(.top, 40)
                } else {
                    Text(headerLine())
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)

                    CardBox {
                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Name deines Servers")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Brand.muted)
                                TextField("z. B. Survival mit Freunden",
                                          text: $name)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: name) { nv in
                                        if nv.count > 60 {
                                            name = String(nv.prefix(60))
                                        }
                                    }
                            }
                            Picker("Spiel", selection: $eggId) {
                                ForEach(games.indices, id: \.self) { i in
                                    Text("\(games[i]["name"] ?? "")")
                                        .tag("\(games[i]["id"] ?? "")")
                                }
                            }
                            .onChange(of: eggId) { _ in renderEnv() }

                            ForEach(envOrder, id: \.self) { key in
                                envField(key)
                            }

                            if locations.count > 1 {
                                Picker("Standort", selection: $nodeId) {
                                    ForEach(locations.indices, id: \.self) { i in
                                        Text("\(locations[i]["name"] ?? "")")
                                            .tag("\(locations[i]["id"] ?? "")")
                                    }
                                }
                            }

                            let showPay = plan["free"] as? Bool != true
                                && !test && plan["credit"] as? Bool == true
                            if showPay {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Bezahlen mit · dein Guthaben: \(shop["balance"] ?? "")")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                    Picker("", selection: Binding(
                                        get: { pay },
                                        set: { v in
                                            pay = v
                                            syncPay()
                                        }
                                    )) {
                                        if plan["paypal"] as? Bool == true {
                                            Text("PayPal, monatlich")
                                                .tag("paypal")
                                        }
                                        Text("Guthaben, monatlich (\(plan["price"] ?? ""))")
                                            .tag("credit_month")
                                        let yearly = "\(plan["yearly"] ?? "")"
                                        if !yearly.isEmpty {
                                            Text("Guthaben, jährlich (\(yearly), −\(shop["yearly_discount"] ?? "") %)")
                                                .tag("credit_year")
                                        }
                                    }
                                }
                            }

                            let showCoupon = plan["free"] as? Bool != true
                                && !test && !credit
                            if showCoupon {
                                HStack(spacing: 8) {
                                    TextField("Gutscheincode (optional)",
                                              text: $coupon)
                                        .textFieldStyle(.roundedBorder)
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.characters)
                                        .onSubmit { Task { await checkCoupon() } }
                                    Button {
                                        Task { await checkCoupon() }
                                    } label: {
                                        Text("Prüfen")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .buttonStyle(.bordered)
                                }
                                if !couponMsg.isEmpty {
                                    Text(couponMsg)
                                        .font(.system(size: 12))
                                        .foregroundStyle(couponOk
                                                         ? Brand.success
                                                         : Brand.error)
                                }
                            }

                            CardBox {
                                VStack(spacing: 2) {
                                    Text("Erster Monat")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                    Text(test ? "Gratis" : first)
                                        .font(.system(size: 24, weight: .heavy))
                                    Text(test
                                         ? "Endet nach der Testzeit von selbst"
                                         : monthly)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Brand.muted)
                                }
                                .frame(maxWidth: .infinity)
                            }

                            if let termsUrl = shop["terms"] {
                                Toggle(isOn: $terms) {
                                    Button {
                                        if let u = URL(string: "\(termsUrl)") {
                                            UIApplication.shared.open(u)
                                        }
                                    } label: {
                                        Text("Ich akzeptiere die AGB")
                                            .font(.system(size: 15))
                                            .underline()
                                            .foregroundStyle(Brand.accentText)
                                    }
                                }
                                .tint(Brand.accent)
                            }

                            Button {
                                Task { await submit() }
                            } label: {
                                if busy {
                                    ProgressView().frame(maxWidth: .infinity)
                                } else {
                                    Text(submitLabel())
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Brand.accent)
                            .disabled(busy)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("\(plan["name"] ?? "Paket")")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    @ViewBuilder
    private func envField(_ key: String) -> some View {
        let label = envLabel(key)
        if let opts = envOptions[key] {
            Picker(label, selection: Binding(
                get: { envValues[key] ?? "" },
                set: { envValues[key] = $0 }
            )) {
                Text("–").tag("")
                ForEach(opts, id: \.self) { o in
                    Text(o).tag(o)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(Brand.muted)
                TextField(label, text: Binding(
                    get: { envValues[key] ?? "" },
                    set: { envValues[key] = $0 }
                ))
                .textFieldStyle(.roundedBorder)
            }
        }
    }

    private func headerLine() -> String {
        let price = "\(plan["price"] ?? "")"
        let suffix = plan["free"] as? Bool == true ? "" : " pro Monat"
        let specs = shopSpecs(plan).components(separatedBy: " · ")
            .prefix(3).joined(separator: " · ")
        return "\(price)\(suffix) · \(specs)"
    }

    private func submitLabel() -> String {
        if busy { return "Bestellt …" }
        if test { return "Testserver starten" }
        if plan["free"] as? Bool == true { return "Gratis-Server erstellen" }
        return credit ? "Mit Guthaben zahlen" : "Weiter zu PayPal"
    }

    private func envLabel(_ key: String) -> String {
        let envKey = key.hasPrefix("env.") ? String(key.dropFirst(4)) : key
        for g in games where "\(g["id"] ?? "")" == eggId {
            for v in (g["variables"] as? [[String: Any]]) ?? []
                where "\(v["env"] ?? "")" == envKey {
                let desc = "\(v["description"] ?? "")"
                let n = "\(v["name"] ?? "")"
                return desc.isEmpty ? n : "\(n) · \(desc)"
            }
        }
        return envKey
    }

    private func renderEnv() {
        var options: [String: [String]] = [:]
        var order: [String] = []
        var values: [String: String] = [:]
        for g in games where "\(g["id"] ?? "")" == eggId {
            for v in (g["variables"] as? [[String: Any]]) ?? [] {
                let rules = "\(v["rules"] ?? "")"
                let key = "env.\(v["env"] ?? "")"
                order.append(key)
                values[key] = envValues[key] ?? "\(v["default"] ?? "")"
                if let m = rules.firstMatch(pattern: #"in:([^|]+)"#) {
                    options[key] = m.components(separatedBy: ",")
                }
            }
        }
        envOrder = order
        envValues = values
        envOptions = options
    }

    private func syncPay() {
        let p = plan
        if pay == "credit_year" {
            first = "\(p["yearly"] ?? "")"
            monthly = "für 12 Monate, danach automatisch aus dem Guthaben"
        } else {
            let pFirst = p["first"]
            first = (!credit && pFirst != nil) ? "\(pFirst ?? "")"
                                               : "\(p["price"] ?? "")"
            monthly = credit
                ? "pro Monat, automatisch aus dem Guthaben"
                : "danach \(p["price"] ?? "") pro Monat"
        }
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let suffix = test ? "?test=1" : ""
            let r = try await session.api.get("/shop/\(planId)\(suffix)")
            d = r.data as? [String: Any] ?? [:]
            shop = ((try? await session.api.get("/shop"))?.data
                    as? [String: Any]) ?? [:]
            if let g = games.first { eggId = "\(g["id"] ?? "")" }
            if let l = locations.first { nodeId = "\(l["id"] ?? "")" }
            pay = plan["paypal"] as? Bool == true ? "paypal" : "credit_month"
            first = "\(plan["first"] ?? plan["price"] ?? "")"
            monthly = plan["free"] as? Bool == true
                ? "Kostenlos"
                : "danach \(plan["price"] ?? "") pro Monat"
            renderEnv()
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func checkCoupon() async {
        let code = coupon.trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty else { return }
        let enc = code.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed) ?? ""
        do {
            let r = try await session.api
                .get("/shop/\(planId)/coupon?code=\(enc)")
            couponOk = r.data["ok"] as? Bool ?? false
            couponMsg = "\(r.data["message"] ?? "")"
            if couponOk {
                first = "\(r.data["first"] ?? "")"
                monthly = "danach \(r.data["monthly"] ?? "") pro Monat"
            }
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }

    private func submit() async {
        guard !busy else { return }
        var envOut: [String: String] = [:]
        for (k, v) in envValues {
            guard k.hasPrefix("env.") else { continue }
            envOut[String(k.dropFirst(4))] = v
        }
        var body: [String: Any] = [
            "server_name": name.trimmingCharacters(in: .whitespaces),
            "terms": terms || shop["terms"] == nil,
            "env": envOut
        ]
        if let e = Int(eggId) { body["egg_id"] = e }
        else { body["egg_id"] = NSNull() }
        if let n = Int(nodeId) { body["node_id"] = n }
        else { body["node_id"] = NSNull() }
        let p = plan
        if p["free"] as? Bool == true || test || credit {
            body["coupon"] = NSNull()
        } else {
            let c = coupon.trimmingCharacters(in: .whitespaces)
            body["coupon"] = c.isEmpty ? NSNull() : c
        }
        if !pay.isEmpty { body["pay"] = pay }
        if test { body["test"] = 1 }

        busy = true
        do {
            let r = try await session.api.post("/shop/\(planId)", body: body)
            if r.data["pay"] as? Bool == true {
                let urlStr = "\(r.data["url"] ?? "")"
                if let u = URL(string: urlStr) {
                    _ = await UIApplication.shared.open(u)
                }
                // Flutter: context.go('/billing') + Sheet
                router.tab = .billing
                router.billingPath = []
                await paypalSheet(urlStr)
            } else {
                ToastCenter.shared.show((r.data["message"] as? String) ?? "OK")
                router.tab = .services
                router.servicesPath = []
            }
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
        busy = false
    }

    @MainActor
    private func paypalSheet(_ urlStr: String) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void,
                                              Never>) in
            let alert = UIAlertController(
                title: "Bezahlung bei PayPal",
                message: "Schließ die Zahlung im Browser ab. Danach wird dein Server automatisch eingerichtet, das dauert etwa eine Minute.",
                preferredStyle: .actionSheet)
            alert.addAction(UIAlertAction(title: "Fertig, Status prüfen",
                                          style: .default) { _ in
                cont.resume()
            })
            alert.addAction(UIAlertAction(title: "PayPal nochmal öffnen",
                                          style: .default) { _ in
                if let u = URL(string: urlStr) {
                    UIApplication.shared.open(u)
                }
                cont.resume()
            })
            alert.addAction(UIAlertAction(title: "Abbrechen",
                                          style: .cancel) { _ in
                cont.resume()
            })
            topViewController()?.present(alert, animated: true)
        }
        // Flutter: onTap "Fertig" → context.go('/services')
        router.tab = .services
        router.servicesPath = []
    }
}

// ── Paket wechseln – GET/POST /billing/{id}/change ──────────────────────────

struct ChangePlanView: View {
    let subId: String
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    @State private var d: [String: Any] = [:]
    @State private var loading = true
    @State private var err: String?

    private var plans: [[String: Any]] {
        (d["plans"] as? [[String: Any]]) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let err, d.isEmpty && !loading {
                    FailureView(message: err) { Task { await load() } }
                } else if loading && d.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    Text("Aktuell: \(d["current"] ?? "")")
                        .font(.system(size: 14))
                        .foregroundStyle(Brand.muted)
                    if plans.isEmpty {
                        EmptyBox(icon: "square.stack.3d.up",
                                 text: "Für dieses Spiel gibt es gerade kein anderes Paket.")
                    } else {
                        ForEach(plans.indices, id: \.self) { i in
                            planRow(plans[i])
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
        .navigationTitle("Paket wechseln")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if d.isEmpty && err == nil { Task { await load() } } }
    }

    private func planRow(_ p: [String: Any]) -> some View {
        let free = p["free"] as? Bool ?? false
        let suffix = free ? "" : " / Monat"
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(p["name"] ?? "")")
                .font(.system(size: 17, weight: .bold))
            Text("\(p["price"] ?? "")\(suffix)")
                .font(.system(size: 15, weight: .bold))
            Text(shopSpecs(p))
                .font(.system(size: 13))
                .foregroundStyle(Brand.muted)
            Button {
                Task { await change(p) }
            } label: {
                Text("Wechseln")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.accent)
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func load() async {
        loading = true
        err = nil
        do {
            let r = try await session.api.get("/billing/\(subId)/change")
            d = r.data as? [String: Any] ?? [:]
        } catch let e as ApiError {
            err = e.message
        } catch {
            err = "Etwas ist schiefgelaufen."
        }
        loading = false
    }

    private func change(_ p: [String: Any]) async {
        let free = p["free"] as? Bool ?? false
        let text = free
            ? "Die neuen Werte gelten sofort."
            : "PayPal fragt dich nach der Bestätigung des neuen Betrags. Die neuen Werte gelten, sobald PayPal bestätigt."
        guard await confirmAsk(title: "Zu „\(p["name"] ?? "")“ wechseln?",
                               message: text,
                               okLabel: "Wechseln") else { return }
        do {
            let r = try await session.api.post(
                "/billing/\(subId)/change",
                body: ["plan_id": p["id"] as Any? ?? NSNull()])
            if let urlStr = r.data["url"] as? String, !urlStr.isEmpty,
               let u = URL(string: urlStr) {
                _ = await UIApplication.shared.open(u)
                ToastCenter.shared.show(
                    "Bestätige den Wechsel bei PayPal.")
            }
            dismiss()
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}
