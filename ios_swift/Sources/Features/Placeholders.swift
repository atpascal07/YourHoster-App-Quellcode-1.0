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
                        // Paketwechsel folgt mit dem Shop-Batch.
                        SubPlaceholderView(title: "Paket wechseln",
                                           serverId: id)
                    case .shop:
                        ShopView()
                    default:
                        EmptyView()
                    }
                }
        }
    }
}

struct AccountTabView: View {
    @EnvironmentObject var router: AppRouter
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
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
                    case .ticketNew(let sid):
                        NewTicketView(serverId: sid)
                    case .team:
                        SubPlaceholderView(title: "Team-Modus",
                                           serverId: "")
                    default: EmptyView()
                    }
                }
                .onReceive(router.$pendingAccount) { r in
                    if let r {
                        path.append(r)
                        router.pendingAccount = nil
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

struct ShopView: View {
    var body: some View {
        ScrollView {
            CardBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Shop")
                        .font(.title3.weight(.bold))
                    Text("Game-Store folgt im nächsten Migrationsschritt.")
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(16)
        }
        .navigationTitle("Shop")
        .navigationBarTitleDisplayMode(.inline)
    }
}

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
