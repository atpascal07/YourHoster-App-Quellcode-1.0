import SwiftUI

/// App-Shell mit 5 Tabs (Glass-TabBar auf iOS 26) und zentraler Navigation.
/// Tab-Reihenfolge 1:1 wie `StatefulShellBranch` der Flutter-App.
struct RootView: View {
    @EnvironmentObject var session: Session
    @StateObject private var router = AppRouter.shared

    var body: some View {
        ZStack {
            Brand.background.ignoresSafeArea()
            tabBody
        }
        .environmentObject(router)
        .toastHost()
    }

    private var tabBody: some View {
        TabView(selection: $router.tab) {
            NavigationStack(path: $router.overviewPath) {
                OverviewView()
                    .serverDestinations()
            }
            .tabItem { Label("Übersicht", systemImage: "house.fill") }
            .tag(AppRouter.Tab.overview)

            ServicesView()
                .tabItem { Label("Dienste", systemImage: "server.rack") }
                .tag(AppRouter.Tab.services)

            SupportTabView()
                .tabItem { Label("Support", systemImage: "questionmark.circle") }
                .tag(AppRouter.Tab.support)

            BillingTabView()
                .tabItem { Label("Finanzen", systemImage: "creditcard") }
                .tag(AppRouter.Tab.billing)

            AccountTabView()
                .tabItem { Label("Konto", systemImage: "person.crop.circle") }
                .tag(AppRouter.Tab.account)
        }
    }
}

/// Sub-Screen zu einem `ServerSub`-Ziel (Batch 2: echte Screens).
@ViewBuilder
func subScreen(_ sub: ServerSub, id: String) -> some View {
    switch sub {
    case .backups: BackupsView(serverId: id)
    case .databases: DatabasesView(serverId: id)
    case .startup: StartupView(serverId: id)
    case .members: MembersView(serverId: id)
    case .players: PlayersView(serverId: id)
    case .schedules: SchedulesView(serverId: id)
    case .props: PropertiesView(serverId: id)
    case .version: VersionView(serverId: id)
    case .mods: ModsView(serverId: id)
    case .page: PageView(serverId: id)
    case .console: ConsoleView(serverId: id)
    }
}

extension View {
    /// Gemeinsame Navigationsziele für Server-Sub-Screens
    /// (identisch in Übersicht- und Dienste-Stack).
    func serverDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .server(let id):
                ServerDetailView(serverId: id)
            case .console(let id):
                ConsoleView(serverId: id)
            case .sub(let sub, let id):
                subScreen(sub, id: id)
            case .notifications:
                NotificationsView()
            case .shop:
                ShopView()
            case .plan(let id, let test):
                PlanView(planId: id, test: test)
            case .changelog:
                ChangelogView()
            case .ticketNew(let sid):
                NewTicketView(serverId: sid)
            default:
                EmptyView()
            }
        }
    }
}
