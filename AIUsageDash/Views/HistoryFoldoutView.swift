import SwiftUI

struct HistoryFoldoutView: View {
    let history: HistoryIndex
    @State private var isExpanded = false
    @State private var query = ""
    @State private var selectedId: ConversationRecord.ID?

    private var filteredConversations: [ConversationRecord] {
        history.conversations.filter { $0.matches(query) }
    }

    private var selectedConversation: ConversationRecord? {
        let fallback = filteredConversations.first
        guard let selectedId else { return fallback }
        return filteredConversations.first { $0.id == selectedId } ?? fallback
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                searchField
                currentContext
                conversationList
            }
            .padding(.top, 8)
        } label: {
            HStack(spacing: 8) {
                Label("History", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Text("\(history.conversations.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search conversations", text: $query)
                .textFieldStyle(.plain)
        }
        .font(.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var currentContext: some View {
        if let record = selectedConversation {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: record.source.systemImage)
                        .foregroundStyle(.secondary)
                    Text(record.source.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    launchButton(for: record)
                    Text(record.updatedAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(record.summary)
                    .font(.caption)
                    .lineLimit(3)
                    .foregroundStyle(.primary)
                if let path = record.projectPath {
                    Text(shortPath(path))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private var conversationList: some View {
        if let error = history.error {
            Text(error)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
        } else if filteredConversations.isEmpty {
            Text(query.isEmpty ? "No conversations indexed yet." : "No matching conversations.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
        } else {
            VStack(spacing: 0) {
                ForEach(filteredConversations.prefix(6)) { record in
                    HistoryRow(
                        record: record,
                        isSelected: record.id == selectedConversation?.id
                    ) {
                        selectedId = record.id
                    } onOpen: {
                        open(record)
                    }
                    if record.id != filteredConversations.prefix(6).last?.id {
                        Divider().padding(.leading, 28)
                    }
                }
            }
        }
    }

    private func shortPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private func open(_ record: ConversationRecord) {
        guard let launchURL = record.launchURL else { return }
        NSWorkspace.shared.open(launchURL)
    }

    @ViewBuilder
    private func launchButton(for record: ConversationRecord) -> some View {
        if record.launchURL != nil {
            Button {
                open(record)
            } label: {
                Image(systemName: "arrow.up.forward.square")
                    .imageScale(.small)
            }
            .buttonStyle(.plain)
            .help("Open conversation source")
        }
    }
}

private struct HistoryRow: View {
    let record: ConversationRecord
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: record.source.systemImage)
                .foregroundStyle(isSelected ? .blue : .secondary)
                .frame(width: 18)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.title)
                        .font(.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(record.messageCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if record.launchURL != nil {
                        Button(action: onOpen) {
                            Image(systemName: "arrow.up.forward.square")
                                .imageScale(.small)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Open conversation source")
                    }
                }
                Text(record.snippet)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 7)
        .padding(.horizontal, 6)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.accentColor.opacity(0.12))
            }
        }
        .onTapGesture(perform: onSelect)
    }
}
