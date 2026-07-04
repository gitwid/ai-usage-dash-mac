import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var store: UsageStore
    @Environment(\.openSettings) var openSettings
    @Environment(\.openWindow) var openWindow

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            cards
            Divider()
            HistoryFoldoutView(history: store.history)
            Divider()
            footer
        }
        .frame(width: 380)
        .task {
            guard !UsageStore.isUnitTesting else { return }
            await store.refresh()
        }
    }

    private var header: some View {
        HStack {
            Text("AI Usage")
                .font(.headline)
            Text(monthLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "agent-router")
            } label: {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .imageScale(.medium)
            }
            .buttonStyle(.plain)
            .help("Open AgentRouter")
            cavemanBadge
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: {
                Image(systemName: "gear").imageScale(.medium)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var cavemanBadge: some View {
        Label(store.cavemanStatus.state.displayName,
              systemImage: store.cavemanStatus.state.systemImage)
            .labelStyle(.iconOnly)
            .imageScale(.small)
            .foregroundStyle(cavemanColor)
            .help(cavemanHelp)
    }

    private var cards: some View {
        VStack(spacing: 0) {
            ProviderCard(summary: store.claude)
            Divider().padding(.leading, 64)
            ProviderCard(summary: store.openai)
            Divider().padding(.leading, 64)
            CursorCard(summary: store.cursor)
        }
    }

    private var footer: some View {
        HStack {
            if let date = store.lastRefreshed {
                Text("Updated \(date.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("Refresh") {
                Task { await store.refresh() }
            }
            .font(.caption)
            .buttonStyle(.plain)
            .foregroundStyle(.blue)
            .disabled(store.isRefreshing)

            Divider().frame(height: 12)

            Button("Quit") { NSApp.terminate(nil) }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var monthLabel: String {
        Date().formatted(.dateTime.month(.wide))
    }

    private var cavemanColor: Color {
        switch store.cavemanStatus.state {
        case .active: .green
        case .globalInstalled: .blue
        case .projectSkills: .orange
        case .missing: .secondary
        }
    }

    private var cavemanHelp: String {
        let paths = store.cavemanStatus.detectedPaths.prefix(3).joined(separator: "\n")
        if paths.isEmpty {
            return store.cavemanStatus.detail
        }
        return "\(store.cavemanStatus.detail)\n\(paths)"
    }
}
