import SwiftUI

/// Navigationsziele – entsprechen den Pfaden der Flutter-App.
enum Route: Hashable {
    case server(String)
    case console(String)
    case sub(ServerSub, serverId: String)
    case notifications
    case profile
    case security
    case changelog
    case shop
    case ticketNew(serverId: String?)
    case ticket(String)
    case help
    case helpArticle(String)
    case wallet
    case manage(String)
    case changePlan(String)
    case address
    case tokens
    case push
    case ideas
    case team
    case teamTickets
    case teamTicket(String)
    case teamServers
    case plan(String, test: Bool)
}

/// Sub-Screens unter `/services/server/{id}/…`.
enum ServerSub: String, Hashable, CaseIterable {
    case console, players, schedules, props, version, mods, page
    case backups, databases, startup, members

    var title: String {
        switch self {
        case .console: return "Konsole"
        case .players: return "Spieler"
        case .schedules: return "Zeitpläne"
        case .props: return "Minecraft-Einstellungen"
        case .version: return "Version & Spiel"
        case .mods: return "Mods"
        case .page: return "Öffentliche Seite"
        case .backups: return "Backups"
        case .databases: return "Datenbanken"
        case .startup: return "Startparameter"
        case .members: return "Mitglieder"
        }
    }
}

/// Zentrale Navigation – Tab-Auswahl und Deep-Links (wie `go()`/`push()`
/// der Flutter-App, aber plattformübergreifend über die TabView).
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    enum Tab: Hashable { case overview, services, support, billing, account }

    @Published var tab: Tab = .overview

    /// Pfad, den der Konto-Tab beim nächsten Erscheinen pushen soll
    /// (z. B. /account/security aus Hinweisen der Übersicht).
    @Published var pendingAccount: Route?

    /// Pfad des Dienste-Stacks (Server-Detail etc.) – wird beim Öffnen
    /// direkt beschickt, damit kein onReceive-Timing verloren geht.
    @Published var servicesPath: [Route] = []

    /// Pfad des Übersicht-Stacks (z. B. News → Changelog, Schritt → Shop).
    @Published var overviewPath: [Route] = []

    /// Pfad des Support-Stacks (Tickets, Hilfe-Center).
    @Published var supportPath: [Route] = []

    /// Pfad des Finanzen-Stacks (Guthaben, Abo verwalten).
    @Published var billingPath: [Route] = []

    /// Pfad des Konto-Stacks (Profil, Sicherheit, Team …).
    @Published var accountPath: [Route] = []

    /// Servernamen für die Kopfzeilen der Sub-Screens (aus dem Detail).
    var serverNames: [String: String] = [:]

    func rememberName(_ name: String, sid: String) {
        guard !name.isEmpty else { return }
        serverNames[sid] = name
    }

    /// Tab wechseln (wie `context.go('/billing')` usw.).
    func go(_ t: Tab) { tab = t }

    /// Server-Detail öffnen (Tab-Wechsel + Push, wie `push('/services/server/x')`).
    func openServer(_ sid: String) {
        if servicesPath.last != .server(sid) {
            servicesPath.append(.server(sid))
        }
        tab = .services
    }

    /// Konto-Sub-Screen öffnen (direkt in den Konto-Stack).
    func pushAccount(_ r: Route) {
        if accountPath.last != r {
            accountPath.append(r)
        }
        if tab != .account { tab = .account }
    }

    /// Shop-Sub-Screen (Paket konfigurieren) im Stack des AKTIVEN Tabs
    /// öffnen – so liegt der Plan immer im selben Stack wie der Shop.
    func pushShopPlan(_ r: Route) {
        switch tab {
        case .overview: overviewPath.append(r)
        case .services: servicesPath.append(r)
        case .billing: billingPath.append(r)
        case .account: accountPath.append(r)
        case .support: supportPath.append(r)
        }
    }
}
