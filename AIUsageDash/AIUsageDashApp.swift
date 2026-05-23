import SwiftUI

@main
struct AIUsageDashApp: App {
    @StateObject private var store = UsageStore()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(store)
        } label: {
            Label("AI Usage", systemImage: "chart.bar.fill")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(store)
                .frame(minWidth: 400, minHeight: 300)
        }
    }
}
