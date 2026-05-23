import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: UsageStore
    @Environment(\.dismiss) var dismiss

    @State private var openAIKey: String = KeychainService.load(key: "openai_api_key") ?? ""
    @State private var showCursorSignIn = false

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
        .frame(width: 440, height: 380)
    }

    private var hookInstalled: Bool {
        FileManager.default.fileExists(
            atPath: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".claude/hooks/log_usage.py").path
        )
    }

    private func save() {
        if openAIKey.isEmpty {
            KeychainService.delete(key: "openai_api_key")
        } else {
            KeychainService.save(key: "openai_api_key", value: openAIKey)
        }
        Task { await store.refresh() }
        dismiss()
    }
}
