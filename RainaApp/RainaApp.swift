import SwiftUI

@main
struct RainaApp: App {
    @State private var coordinator = RainaAssistantCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(coordinator)
                .task {
                    HealthKitSleepService.recordUserActiveTimestamp()
                    await coordinator.onAppAppear()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active || newPhase == .background {
                        HealthKitSleepService.recordUserActiveTimestamp()
                    }
                }
                .onOpenURL { url in
                    coordinator.handleIncomingURL(url)
                }
        }
    }
}
