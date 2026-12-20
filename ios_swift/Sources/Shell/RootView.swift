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
                SubPlaceholderView(title: sub.title, serverId: id)
            case .notifications:
                NotificationsView()
            case .shop:
                ShopView()
            case .changelog:
                ChangelogView()
            case .ticketNew:
                TicketNewView()
            default:
                EmptyView()
            }
        }
    }
}
