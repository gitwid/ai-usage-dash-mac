import Foundation

actor HistoryIndexService {
    private let projectsURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/projects")
    private let routerHistoryStore: RouterHistoryStore

    init(routerHistoryStore: RouterHistoryStore = RouterHistoryStore()) {
        self.routerHistoryStore = routerHistoryStore
    }

    func fetchIndex(limit: Int = 12, cursorSamples: [MetricSample] = []) async -> HistoryIndex {
        let routerRecords = await routerHistoryStore.loadRecords(limit: 20)
        var records: [ConversationRecord] = cursorRecords(from: cursorSamples)
        records.append(contentsOf: Self.routerConversationRecords(from: routerRecords))
        var claudeError: String?

        if FileManager.default.fileExists(atPath: projectsURL.path) {
            let files = Self.transcriptFileURLs(in: projectsURL)
            if files.isEmpty {
                claudeError = "Could not scan Claude Code history."
            } else {
                for fileURL in files {
                    if let record = parseConversation(fileURL) {
                        records.append(record)
                    }
                }
            }
        } else {
            claudeError = "No Claude Code project history found yet."
        }

        let sorted = records
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(limit)

        return HistoryIndex(
            conversations: Array(sorted),
            error: records.isEmpty ? claudeError : nil
        )
    }

    private func cursorRecords(from samples: [MetricSample]) -> [ConversationRecord] {
        let latestBySession = Dictionary(grouping: samples) { $0.sessionId ?? $0.id }
            .compactMap { _, grouped in
                grouped
                    .filter { sample in
                        if case .context = sample.measurement { return sample.source == .cursor }
                        return false
                    }
                    .max { $0.capturedAt < $1.capturedAt }
            }

        return latestBySession.compactMap { sample in
            guard case .context(let context) = sample.measurement else { return nil }
            let sessionId = sample.sessionId ?? sample.id
            let conversationTokens = context.categories
                .first { $0.id == "conversation" }?
                .estimatedTokens ?? 0
            let percent = Int((context.fractionFull * 100).rounded())
            let title = "Cursor context \(shortID(sessionId))"
            let summary = "Context window \(percent)% full with \(context.usedTokens.formatted()) of \(context.maxTokens.formatted()) tokens used."
            let snippet = [
                "Conversation \(conversationTokens.formatted()) tokens",
                sample.model.map { "Model \($0)" },
            ]
            .compactMap { $0 }
            .joined(separator: " · ")
            let indexedText = [title, summary, snippet, sample.model ?? "", sessionId]
                .joined(separator: " ")
                .lowercased()

            return ConversationRecord(
                id: "cursor-\(sessionId)",
                source: .cursor,
                title: title,
                summary: summary,
                snippet: snippet,
                projectPath: nil,
                launchURL: nil,
                messageCount: context.categories.count,
                updatedAt: sample.capturedAt,
                indexedText: indexedText
            )
        }
    }

    private nonisolated func shortID(_ id: String) -> String {
        String(id.prefix(8))
    }

    private nonisolated static func routerConversationRecords(
        from records: [RouterHistoryRecord]
    ) -> [ConversationRecord] {
        records.map { record in
            let selectedPrompt = record.selectedVariant == .caveman
                ? (record.cavemanPrompt ?? record.originalPrompt)
                : record.originalPrompt
            let title = compact(record.originalPrompt, limit: 58)
            let summary = "\(record.selectedAgent.displayName) for \(record.category.displayName.lowercased()) · \(record.rawTokenEstimate.formatted()) → \(record.cavemanTokenEstimate.formatted()) tokens"
            let snippet = compact(selectedPrompt, limit: 120)
            let indexedText = [
                title,
                summary,
                snippet,
                record.originalPrompt,
                record.cavemanPrompt ?? "",
                record.selectedAgent.displayName,
                record.category.displayName,
            ]
            .joined(separator: " ")
            .lowercased()

            return ConversationRecord(
                id: "router-\(record.id.uuidString)",
                source: .agentRouter,
                title: title.isEmpty ? "AgentRouter prompt" : title,
                summary: summary,
                snippet: snippet,
                projectPath: nil,
                launchURL: nil,
                messageCount: 1,
                updatedAt: record.createdAt,
                indexedText: indexedText
            )
        }
    }

    private nonisolated static func transcriptFileURLs(in directory: URL) -> [URL] {
        guard let files = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var urls: [URL] = []
        for case let fileURL as URL in files where fileURL.pathExtension == "jsonl" {
            urls.append(fileURL)
        }
        return urls
    }

    private func parseConversation(_ url: URL) -> ConversationRecord? {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }

        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        var sessionId = url.deletingPathExtension().lastPathComponent
        var cwd: String?
        var latestDate = Date.distantPast
        var messageCount = 0
        var userPrompts: [String] = []
        var assistantSnippets: [String] = []
        var messages: [IndexedMessage] = []

        for line in content.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let entry = try? decoder.decode(ClaudeTranscriptEntry.self, from: data) else {
                continue
            }

            if let entrySessionId = entry.sessionId {
                sessionId = entrySessionId
            }
            if cwd == nil {
                cwd = entry.cwd
            }
            if let timestamp = entry.timestamp, let date = formatter.date(from: timestamp) {
                latestDate = max(latestDate, date)
            }

            switch entry.message?.role {
            case "user":
                if let text = entry.message?.plainText, !text.isEmpty {
                    userPrompts.append(text)
                    messages.append(IndexedMessage(role: "You", text: text, timestamp: entry.timestamp))
                    messageCount += 1
                }
            case "assistant":
                if let text = entry.message?.plainText, !text.isEmpty {
                    assistantSnippets.append(text)
                    messages.append(IndexedMessage(role: "Claude", text: text, timestamp: entry.timestamp))
                    messageCount += 1
                }
            default:
                if entry.type == "queue-operation", entry.operation == "enqueue",
                   let text = entry.content, !text.isEmpty {
                    userPrompts.append(text)
                }
            }
        }

        guard !userPrompts.isEmpty || !assistantSnippets.isEmpty else { return nil }
        if latestDate == Date.distantPast {
            latestDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? Date()
        }

        let firstPrompt = userPrompts.first ?? assistantSnippets.first ?? "Untitled session"
        let title = Self.compact(firstPrompt, limit: 58)
        let summary = summarize(userPrompts: userPrompts, assistantSnippets: assistantSnippets)
        let snippet = Self.compact(userPrompts.last ?? assistantSnippets.last ?? firstPrompt, limit: 120)
        let previewURL = writeHTMLPreview(
            sessionId: sessionId,
            title: title,
            summary: summary,
            projectPath: cwd,
            sourceURL: url,
            messages: messages
        )
        let indexedText = [
            title,
            summary,
            snippet,
            cwd ?? "",
            sessionId,
            userPrompts.prefix(8).joined(separator: " "),
            assistantSnippets.prefix(4).joined(separator: " "),
        ]
        .joined(separator: " ")
        .lowercased()

        return ConversationRecord(
            id: sessionId,
            source: .claudeCode,
            title: title,
            summary: summary,
            snippet: snippet,
            projectPath: cwd,
            launchURL: previewURL ?? url,
            messageCount: messageCount,
            updatedAt: latestDate,
            indexedText: indexedText
        )
    }

    private func summarize(userPrompts: [String], assistantSnippets: [String]) -> String {
        let recentUser = userPrompts.suffix(3).map { Self.compact($0, limit: 72) }
        if recentUser.isEmpty {
            return Self.compact(assistantSnippets.last ?? "Conversation indexed from local transcript.", limit: 150)
        }

        if recentUser.count == 1 {
            return "Working on \(recentUser[0])"
        }

        return "Recent thread: " + recentUser.joined(separator: " / ")
    }

    private func writeHTMLPreview(
        sessionId: String,
        title: String,
        summary: String,
        projectPath: String?,
        sourceURL: URL,
        messages: [IndexedMessage]
    ) -> URL? {
        guard let directory = Self.previewDirectory() else { return nil }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let previewURL = directory.appendingPathComponent("\(sessionId).html")
            try Self.html(
                title: title,
                summary: summary,
                projectPath: projectPath,
                sourceURL: sourceURL,
                messages: messages
            )
            .write(to: previewURL, atomically: true, encoding: .utf8)
            return previewURL
        } catch {
            return nil
        }
    }

    private nonisolated static func previewDirectory() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("AIUsageDash/ConversationPreviews", isDirectory: true)
    }

    private nonisolated static func html(
        title: String,
        summary: String,
        projectPath: String?,
        sourceURL: URL,
        messages: [IndexedMessage]
    ) -> String {
        let project = projectPath.map { "<p class=\"meta\">\(escape($0))</p>" } ?? ""
        let rows = messages.map { message in
            """
            <article class="message">
              <header>
                <strong>\(escape(message.role))</strong>
                <span>\(escape(message.timestamp ?? ""))</span>
              </header>
              <pre>\(escape(message.text))</pre>
            </article>
            """
        }
        .joined(separator: "\n")

        return """
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8">
          <title>\(escape(title))</title>
          <style>
            :root { color-scheme: light dark; }
            body {
              max-width: 920px;
              margin: 0 auto;
              padding: 40px 28px 64px;
              font: 15px -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
              line-height: 1.45;
            }
            h1 { font-size: 28px; line-height: 1.15; margin: 0 0 10px; }
            .summary { color: #6b7280; font-size: 16px; margin: 0 0 8px; }
            .meta { color: #8a8f98; font-size: 13px; margin: 0 0 4px; }
            .source { margin: 20px 0 28px; }
            .source a { color: #2563eb; text-decoration: none; }
            .message {
              border: 1px solid color-mix(in srgb, currentColor 14%, transparent);
              border-radius: 10px;
              padding: 14px 16px;
              margin: 14px 0;
              background: color-mix(in srgb, currentColor 4%, transparent);
            }
            header {
              display: flex;
              justify-content: space-between;
              gap: 16px;
              color: #8a8f98;
              font-size: 12px;
              margin-bottom: 8px;
            }
            header strong { color: inherit; }
            pre {
              white-space: pre-wrap;
              word-wrap: break-word;
              margin: 0;
              font: inherit;
            }
          </style>
        </head>
        <body>
          <h1>\(escape(title))</h1>
          <p class="summary">\(escape(summary))</p>
          \(project)
          <p class="source"><a href="\(sourceURL.absoluteString)">Open raw transcript</a></p>
          \(rows)
        </body>
        </html>
        """
    }

    private static func compact(_ text: String, limit: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard collapsed.count > limit else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: max(0, limit - 1))
        return String(collapsed[..<end]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private nonisolated static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private nonisolated struct IndexedMessage: Sendable {
    let role: String
    let text: String
    let timestamp: String?
}

private nonisolated struct ClaudeTranscriptEntry: Decodable, Sendable {
    let type: String?
    let operation: String?
    let timestamp: String?
    let sessionId: String?
    let cwd: String?
    let content: String?
    let message: ClaudeTranscriptMessage?
}

private nonisolated struct ClaudeTranscriptMessage: Decodable, Sendable {
    let role: String?
    let content: ClaudeContent

    var plainText: String {
        content.plainText
    }
}

private nonisolated enum ClaudeContent: Decodable, Sendable {
    case string(String)
    case blocks([ClaudeContentBlock])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            self = .string(string)
        } else {
            self = .blocks((try? container.decode([ClaudeContentBlock].self)) ?? [])
        }
    }

    var plainText: String {
        switch self {
        case .string(let text):
            text
        case .blocks(let blocks):
            blocks.compactMap(\.text).joined(separator: " ")
        }
    }
}

private nonisolated struct ClaudeContentBlock: Decodable, Sendable {
    let type: String?
    let text: String?
}
