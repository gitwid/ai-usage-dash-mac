import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: UsageStore
    @Environment(\.dismiss) var dismiss

    @State private var openAIKey: String = KeychainService.load(key: "openai_api_key") ?? ""
    @State private var showCursorSignIn = false
    @State private var saveRouterHistory = RouterPreferences.saveHistory

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings")
                .font(.title2).fontWeight(.semibold)

            // OpenAI
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Label("OpenAI API Key", systemImage: "key")
                        .font(.subheadline).fontWeight(.medium)
                    SecureField("sk-...", text: $openAIKey)
                        .textFieldStyle(.roundedBorder)
                    Link("Get a key at platform.openai.com/api-keys",
                         destination: URL(string: "https://platform.openai.com/api-keys")!)
                        .font(.caption)
                }
                .padding(4)
            }

            // Cursor
            GroupBox {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Cursor", systemImage: "cursorarrow.rays")
                            .font(.subheadline).fontWeight(.medium)
                        Text("Sign in once so the app can scrape your usage table")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Sign in to Cursor") {
                        showCursorSignIn = true
                    }
                    .controlSize(.small)
                }
                .padding(4)
            }
            .sheet(isPresented: $showCursorSignIn) {
                CursorSignInView {
                    Task { await store.refresh() }
                }
            }

            // Claude Code
            GroupBox {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Claude Code hook",
                              systemImage: hookInstalled ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(hookInstalled ? .green : .orange)
                        Text(hookInstalled
                             ? "Logging to ~/.claude/usage_log.jsonl — fires when each session ends"
                             : "Hook script missing at ~/.claude/hooks/log_usage.py")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(4)
            }

            // AgentRouter
            GroupBox {
                Toggle(isOn: $saveRouterHistory) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Save AgentRouter history", systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.subheadline).fontWeight(.medium)
                        Text("When enabled, Copy & Open saves prompts to ~/Library/Application Support/AIUsageDash/router_history.jsonl")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .padding(4)
            }

            // Caveman
            GroupBox {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Caveman \(store.cavemanStatus.state.displayName)",
                              systemImage: store.cavemanStatus.state.systemImage)
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(cavemanColor)
                        Text(store.cavemanStatus.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(Array(store.cavemanStatus.detectedPaths.prefix(2)), id: \.self) { path in
                            Text(shortPath(path))
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Link("Install docs",
                         destination: URL(string: "https://github.com/JuliusBrussee/caveman/blob/main/INSTALL.md")!)
                        .font(.caption)
                }
                .padding(4)
            }

            Spacer()

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.escape)
                Button("Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return)
            }
        }
        .padding(24)
        .frame(width: 440, height: 540)
    }

    private var hookInstalled: Bool {
        FileManager.default.fileExists(
            atPath: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".claude/hooks/log_usage.py").path
        )
    }

    private var cavemanColor: Color {
        switch store.cavemanStatus.state {
        case .active: .green
        case .globalInstalled: .blue
        case .projectSkills: .orange
        case .missing: .secondary
        }
    }

    private func shortPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private func save() {
        if openAIKey.isEmpty {
            KeychainService.delete(key: "openai_api_key")
        } else {
            KeychainService.save(key: "openai_api_key", value: openAIKey)
        }
        RouterPreferences.saveHistory = saveRouterHistory
        Task { await store.refresh() }
        dismiss()
    }
}
