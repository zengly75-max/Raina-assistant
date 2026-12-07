import SwiftUI

@main
struct RainaApp: App {
    @State private var coordinator = RainaAssistantCoordinator()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(coordinator)
                .task {
                    await coordinator.onAppAppear()
                }
                .onOpenURL { url in
                    coordinator.handleIncomingURL(url)
                }
        }
    }
}
