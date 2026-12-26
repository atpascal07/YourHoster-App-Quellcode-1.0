import SwiftUI

@main
struct YourHosterApp: App {
    @StateObject private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootContainer(session: session)
                // große Schrift bis ca. 200 %, darüber würde das Layout zerfallen
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .task {
                    await session.restore()
                }
        }
    }
}

/// Wechselt je nach Auth-Status zwischen Splash, Login und App-Shell
/// (Router-Logik identisch zur Flutter-App).
struct RootContainer: View {
    @ObservedObject var session: Session

    var body: some View {
        switch session.status {
        case .unknown:
            ZStack {
                Color(.systemBackground)
                ProgressView()
            }
            .ignoresSafeArea()
        case .unauthenticated:
            LoginView(session: session)
        case .authenticated:
            RootView()
                .environmentObject(session)
        }
    }
}
