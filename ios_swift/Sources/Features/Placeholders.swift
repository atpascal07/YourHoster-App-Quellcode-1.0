import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// Platzhalter-Screens bis zur vollständigen Übernahme der Flutter-Screens.
// Jeder Screen wird in den nächsten Schritten1:1 aus `flutter/lib/features/`
// übersetzt (identische API-Aufrufe, deutsche Texte).
// ─────────────────────────────────────────────────────────────────────────────

private struct MigrationPlaceholder: View {
    let title: String
    let detail: String

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()
                VStack(spacing: 10) {
                    Image(systemName: "hammer")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(title)
                        .font(.title3.bold())
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
            .navigationTitle(title)
        }
    }
}

struct OverviewTab: View {
    @ObservedObject var session: Session
    var body: some View {
        MigrationPlaceholder(
            title: "Übersicht",
            detail: "Wird als Nächstes aus der Flutter-App übernommen."
        )
    }
}

struct ServicesTab: View {
    @ObservedObject var session: Session
    var body: some View {
        MigrationPlaceholder(
            title: "Dienste",
            detail: "Wird als Nächstes aus der Flutter-App übernommen."
        )
    }
}

struct SupportTab: View {
    @ObservedObject var session: Session
    var body: some View {
        MigrationPlaceholder(
            title: "Support",
            detail: "Wird als Nächstes aus der Flutter-App übernommen."
        )
    }
}

struct BillingTab: View {
    @ObservedObject var session: Session
    var body: some View {
        MigrationPlaceholder(
            title: "Finanzen",
            detail: "Wird als Nächstes aus der Flutter-App übernommen."
        )
    }
}

struct AccountTab: View {
    @ObservedObject var session: Session
    var body: some View {
        AccountContent(session: session)
    }
}

/// Konto-Tab: zuerst echter Account-Inhalt mit Abmeldung, damit die
/// Session-Logik sofort testbar ist; weitere Sub-Screens folgen.
private struct AccountContent: View {
    @ObservedObject var session: Session
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            List {
                if let user = session.user {
                    Section("Konto") {
                        LabeledContent("Name", value: user.name)
                        LabeledContent("E-Mail", value: user.email)
                        LabeledContent("Rolle", value: user.role)
                    }
                }
                Section {
                    Button("Abmelden", role: .destructive) {
                        confirmLogout = true
                    }
                }
            }
            .navigationTitle("Konto")
            .confirmationDialog("Wirklich abmelden?",
                                isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) {
                    Task { await session.logout() }
                }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }
}
