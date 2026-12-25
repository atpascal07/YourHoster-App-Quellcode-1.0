import WidgetKit
import SwiftUI

// MARK: - Data

struct WidgetServer: Decodable, Identifiable {
    let id: String
    let name: String
    let state: String
    let players: Int?
    let max: Int?
}

struct WidgetPayment: Decodable {
    let label: String
    let amount: String
}

struct WidgetData: Decodable {
    let unread: Int
    let servers: [WidgetServer]
    let next_payment: WidgetPayment?
}

enum WidgetState {
    case data(WidgetData)
    case signedOut
    case offline
}

struct YHEntry: TimelineEntry {
    let date: Date
    let state: WidgetState
}

// MARK: - Loading

struct YHProvider: TimelineProvider {
    static let group = "group.at.yourhoster.app"

    func placeholder(in context: Context) -> YHEntry {
        YHEntry(date: Date(), state: .data(Self.sample))
    }

    func getSnapshot(in context: Context, completion: @escaping (YHEntry) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        load { completion(YHEntry(date: Date(), state: $0)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<YHEntry>) -> Void) {
        load { state in
            // iOS decides the real interval; 15 minutes is the wish
            let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
            completion(Timeline(entries: [YHEntry(date: Date(), state: state)], policy: .after(next)))
        }
    }

    private func load(_ done: @escaping (WidgetState) -> Void) {
        let d = UserDefaults(suiteName: Self.group)
        guard let token = d?.string(forKey: "token"), !token.isEmpty else { return done(.signedOut) }
        let api = d?.string(forKey: "api") ?? "https://yourhoster.at/api/v1/app"
        guard let url = URL(string: api + "/widget") else { return done(.offline) }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { d?.removeObject(forKey: "token"); return done(.signedOut) }
            guard code == 200, let data, let parsed = try? JSONDecoder().decode(WidgetData.self, from: data) else { return done(.offline) }
            done(.data(parsed))
        }.resume()
    }

    static let sample = WidgetData(unread: 2, servers: [
        WidgetServer(id: "1", name: "Survival", state: "running", players: 4, max: 20),
        WidgetServer(id: "2", name: "FiveM RP", state: "offline", players: nil, max: nil),
        WidgetServer(id: "3", name: "Meine Cloud", state: "cloud", players: nil, max: nil),
    ], next_payment: WidgetPayment(label: "3. Jän.", amount: "4,99 €"))
}

// MARK: - Views

private let brand = Color(red: 0.31, green: 0.48, blue: 1.0)
private let muted = Color(red: 0.60, green: 0.64, blue: 0.74)

private func dotColor(_ s: String) -> Color {
    switch s {
    case "running", "cloud": return Color(red: 0.18, green: 0.85, blue: 0.56)
    case "starting", "stopping", "installing": return Color(red: 0.95, green: 0.70, blue: 0.24)
    case "offline", "suspended": return Color(red: 0.94, green: 0.34, blue: 0.42)
    default: return muted
    }
}

private func stateText(_ s: WidgetServer) -> String {
    if s.state == "running", let p = s.players { return s.max != nil ? "\(p)/\(s.max!)" : "\(p) Spieler" }
    switch s.state {
    case "running": return "Online"
    case "cloud": return "Bereit"
    case "starting": return "Startet"
    case "stopping": return "Stoppt"
    case "installing": return "Installiert"
    case "offline": return "Offline"
    case "suspended": return "Pausiert"
    default: return "…"
    }
}

struct YHWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: YHEntry

    var body: some View {
        Group {
            switch entry.state {
            case .signedOut: message("Öffne die App und melde dich an.")
            case .offline: message("Gerade keine Verbindung.")
            case .data(let d): content(d)
            }
        }
        .widgetURL(URL(string: "yourhoster://open/dashboard"))
    }

    private func header(_ d: WidgetData?) -> some View {
        HStack(spacing: 8) {
            Image("WidgetLogo").resizable().frame(width: 20, height: 20).clipShape(Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("Your Hoster").font(.system(size: 13, weight: .bold))
                if let d, !d.servers.isEmpty {
                    let on = d.servers.filter { $0.state == "running" || $0.state == "cloud" }.count
                    Text("\(on) von \(d.servers.count) online").font(.system(size: 11)).foregroundColor(muted)
                }
            }
            Spacer(minLength: 0)
            if let d, d.unread > 0 {
                Text(d.unread > 99 ? "99+" : "\(d.unread)")
                    .font(.system(size: 11, weight: .bold)).foregroundColor(.white)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill(brand))
            }
        }
    }

    private func message(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(nil)
            Spacer()
            Text(text).font(.system(size: 13)).foregroundColor(muted)
            Spacer()
        }
    }

    @ViewBuilder private func content(_ d: WidgetData) -> some View {
        let rows = family == .systemSmall ? 3 : (family == .systemLarge ? 8 : 4)
        VStack(alignment: .leading, spacing: 6) {
            header(d)
            if d.servers.isEmpty {
                Spacer()
                Text("Noch kein Server.").font(.system(size: 13)).foregroundColor(muted)
            } else {
                ForEach(d.servers.prefix(rows)) { s in
                    Link(destination: URL(string: "yourhoster://open/servers/\(s.id)")!) {
                        HStack(spacing: 8) {
                            Circle().fill(dotColor(s.state)).frame(width: 8, height: 8)
                            Text(s.name).font(.system(size: 13)).lineLimit(1)
                            Spacer(minLength: 4)
                            if family != .systemSmall {
                                Text(stateText(s)).font(.system(size: 12)).foregroundColor(muted).lineLimit(1)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if family != .systemSmall, let p = d.next_payment {
                Text("Nächste Zahlung \(p.label) · \(p.amount)").font(.system(size: 11)).foregroundColor(muted).lineLimit(1)
            }
        }
    }
}

// MARK: - Widget

struct YourHosterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "YourHosterServers", provider: YHProvider()) { entry in
            if #available(iOS 17.0, *) {
                YHWidgetView(entry: entry)
                    .containerBackground(Color(red: 0.04, green: 0.06, blue: 0.12), for: .widget)
                    .foregroundColor(.white)
            } else {
                YHWidgetView(entry: entry)
                    .padding()
                    .background(Color(red: 0.04, green: 0.06, blue: 0.12))
                    .foregroundColor(.white)
            }
        }
        .configurationDisplayName("Server-Status")
        .description("Deine Server, ungelesene Mitteilungen und die nächste Zahlung.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct YourHosterWidgetBundle: WidgetBundle {
    var body: some Widget {
        YourHosterWidget()
    }
}
