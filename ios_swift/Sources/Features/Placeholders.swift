import SwiftUI

// ── Noch nicht migrierte Screens (Platzhalter, deutsche Texte) ──────────────
// Reihenfolge der weiteren Migration: Account → Shop → Team.
// Support und Finanzen sind migriert (Batch 3a).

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

/// Sub-Screens unter Server-Detail – 1:1-Texte der Flutter-Placeholder.
struct SubPlaceholderView: View {
    let title: String
    let serverId: String

    private var note: String {
        switch title {
        case "Backups":
            return "In der Mobile-Phase noch nicht eingebunden"
        case "Datenbanken":
            return "Diese Funktion ist nur in der Web-App verfügbar"
        case "Startparameter", "Mitglieder":
            return "Nur in der Web-App verfügbar"
        default:
            return "Diese Funktion ist nur in der Web-App verfügbar"
        }
    }

    var body: some View {
        ScrollView {
            CardBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.title3.weight(.bold))
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(16)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// ── Einzelne Platzhalter-Ziele (Router) ─────────────────────────────────────

struct TicketNewView: View {
    var body: some View {
        ScrollView {
            CardBox {
                Text("Neues Ticket folgt im nächsten Migrationsschritt.")
                    .font(.subheadline)
                    .foregroundStyle(Brand.muted)
            }
            .padding(16)
        }
        .navigationTitle("Neues Ticket")
        .navigationBarTitleDisplayMode(.inline)
    }
}
