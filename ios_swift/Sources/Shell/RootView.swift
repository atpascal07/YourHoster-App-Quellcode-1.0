import SwiftUI

/// Tab-Shell: 5 Tabs mit eigenem NavigationStack – Reihenfolge und Titel
/// identisch zur Alt-App: Übersicht · Dienste · Support · Finanzen · Konto.
///
/// Die `TabView` wird auf iOS 26+ automatisch vom System mit Liquid Glass
/// gerendert (echtes UITabBar-Design), auf älteren Versionen als klassische
/// TabBar.
struct RootView: View {
    @ObservedObject var session: Session

    var body: some View {
        TabView {
            OverviewTab(session: session)
                .tabItem { Label("Übersicht", systemImage: "house") }

            ServicesTab(session: session)
                .tabItem { Label("Dienste", systemImage: "square.stack.3d.up") }

            SupportTab(session: session)
                .tabItem { Label("Support", systemImage: "questionmark.circle") }

            BillingTab(session: session)
                .tabItem { Label("Finanzen", systemImage: "eurosign") }

            AccountTab(session: session)
                .tabItem { Label("Konto", systemImage: "person") }
        }
        .tint(Brand.accent)
    }
}
