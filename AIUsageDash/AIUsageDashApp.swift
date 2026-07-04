import SwiftUI

@main
struct AIUsageDashApp: App {
    @StateObject private var store = UsageStore()

    init() {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            UserDefaults.standard.set(true, forKey: UsageStore.unitTestingDefaultsKey)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(store)
        } label: {
            Label("AI Usage", systemImage: "chart.bar.fill")
        }
        .menuBarExtraStyle(.window)

        WindowGroup("AgentRouter", id: "agent-router") {
            AgentRouterView()
                .environmentObject(store)
        }
        .defaultSize(width: 960, height: 640)

        Settings {
            SettingsView()
                .environmentObject(store)
                .frame(minWidth: 400, minHeight: 300)
        }
    }
}
