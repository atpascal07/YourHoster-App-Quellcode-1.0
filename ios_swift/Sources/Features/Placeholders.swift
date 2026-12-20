import SwiftUI

// ── Noch nicht migrierte Screens (Platzhalter, deutsche Texte) ──────────────
// Reihenfolge der weiteren Migration: Support → Finanzen → Account →
// Shop → Team → Sub-Screens unter Server-Detail.

struct SupportTabView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                CardBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Support")
                            .font(.title2.weight(.bold))
                        Text("In dieser Phase noch nicht eingebunden.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                        Text("Tickets, Chat und Helpcenter folgen im nächsten Migrationsschritt.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Support")
        }
    }
}

struct BillingTabView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                CardBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Finanzen")
                            .font(.title2.weight(.bold))
                        Text("In dieser Phase noch nicht eingebunden.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                        Text("Rechnungen, Zahlungsarten und Gutschein-Codes folgen im nächsten Migrationsschritt.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Finanzen")
        }
    }
}

struct AccountTabView: View {
    @EnvironmentObject var router: AppRouter
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                CardBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Profil")
                            .font(.title2.weight(.bold))
                        Text("In dieser Phase noch nicht eingebunden.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                        Text("Profil, 2FA und Benachrichtigungen folgen im nächsten Migrationsschritt.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Konto")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .profile: ProfileView()
                case .security: SecurityView()
                case .notifications: NotificationsView()
                case .changelog: ChangelogView()
                case .shop: ShopView()
                case .ticketNew: TicketNewView()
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

struct NotificationsView: View {
    var body: some View {
        ScrollView {
            CardBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Benachrichtigungen")
                        .font(.title3.weight(.bold))
                    Text("Noch keine Benachrichtigungen.")
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(16)
        }
        .navigationTitle("Benachrichtigungen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileView: View {
    var body: some View {
        ScrollView {
            CardBox {
                Text("Profil folgt im nächsten Migrationsschritt.")
                    .font(.subheadline)
                    .foregroundStyle(Brand.muted)
            }
            .padding(16)
        }
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SecurityView: View {
    var body: some View {
        ScrollView {
            CardBox {
                Text("Sicherheit & 2FA folgen im nächsten Migrationsschritt.")
                    .font(.subheadline)
                    .foregroundStyle(Brand.muted)
            }
            .padding(16)
        }
        .navigationTitle("Sicherheit")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ChangelogView: View {
    var body: some View {
        ScrollView {
            CardBox {
                Text("Changelog folgt im nächsten Migrationsschritt.")
                    .font(.subheadline)
                    .foregroundStyle(Brand.muted)
            }
            .padding(16)
        }
        .navigationTitle("Changelog")
        .navigationBarTitleDisplayMode(.inline)
    }
}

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
