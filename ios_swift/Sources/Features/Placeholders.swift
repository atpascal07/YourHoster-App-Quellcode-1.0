import SwiftUI

// ── Tab-Stacks mit eigenen Navigationspfaden ───────────────────────────────
// Alle Flutter-Screens sind migriert; hier bleiben nur die drei
// Tab-Container (Support, Finanzen, Konto) mit ihren destinations.

struct SupportTabView: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        NavigationStack(path: $router.supportPath) {
            SupportView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .ticket(let id):
                        TicketView(ticketId: id)
                    case .ticketNew(let sid):
                        NewTicketView(serverId: sid)
                    case .help:
                        HelpView()
                    case .helpArticle(let id):
                        ArticleView(articleId: id)
                    default:
                        EmptyView()
                    }
                }
        }
    }
}

struct BillingTabView: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        NavigationStack(path: $router.billingPath) {
            BillingView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .wallet:
                        WalletView()
                    case .manage(let id):
                        ManageView(subId: id)
                    case .changePlan(let id):
                        ChangePlanView(subId: id)
                    case .shop:
                        ShopView()
                    case .plan(let id, let test):
                        PlanView(planId: id, test: test)
                    default:
                        EmptyView()
                    }
                }
        }
    }
}

struct AccountTabView: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        NavigationStack(path: $router.accountPath) {
            AccountView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .profile: ProfileView()
                    case .address: AddressView()
                    case .security: SecurityView()
                    case .tokens: TokensView()
                    case .push: PushView()
                    case .ideas: IdeasView()
                    case .notifications: NotificationsView()
                    case .changelog: ChangelogView()
                    case .shop: ShopView()
                    case .plan(let id, let test):
                        PlanView(planId: id, test: test)
                    case .ticketNew(let sid):
                        NewTicketView(serverId: sid)
                    case .team: TeamView()
                    case .teamTickets: TeamTicketsView()
                    case .teamTicket(let id): TeamTicketView(ticketId: id)
                    case .teamServers: TeamServersView()
                    default: EmptyView()
                    }
                }
        }
    }
}
