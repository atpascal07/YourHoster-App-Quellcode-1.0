import SwiftUI

/// Navigationsziele – entsprechen den Pfaden der Flutter-App.
enum Route: Hashable {
    case server(Int)
    case console(Int)
    case sub(ServerSub, serverId: Int)
    case notifications
    case profile
    case security
    case changelog
    case shop
    case ticketNew(serverId: Int?)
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

    /// Server, den der Services-Tab beim nächsten Erscheinen öffnen soll.
    @Published var pendingServer: Int?

    /// Pfad des Übersicht-Stacks (z. B. News → Changelog, Schritt → Shop).
    @Published var overviewPath: [Route] = []

    /// Tab wechseln (wie `context.go('/billing')` usw.).
    func go(_ t: Tab) { tab = t }

    /// Server-Detail öffnen (Tab-Wechsel + Push, wie `push('/services/server/x')`).
    func openServer(_ id: Int) {
        pendingServer = id
        tab = .services
    }

    /// Konto-Sub-Screen anfordern.
    func pushAccount(_ r: Route) {
        pendingAccount = r
        if tab != .account { tab = .account }
    }
}
