import Foundation

enum Provider: String, Codable, CaseIterable {
    case claude = "claude_code"
    case openai = "openai"
    case cursor = "cursor"

    var displayName: String {
        switch self {
        case .claude: "Claude Code"
        case .openai: "OpenAI"
        case .cursor: "Cursor"
        }
    }

    var systemImage: String {
        switch self {
        case .claude: "brain.head.profile"
        case .openai: "sparkles"
        case .cursor: "cursorarrow.rays"
        }
    }
}

struct ProviderSummary: Sendable {
    let provider: Provider
    let totalTokens: Int
    let totalRequests: Int
    let costUSD: Double?
    let lastUpdated: Date?
    let error: String?

    static func placeholder(_ provider: Provider) -> ProviderSummary {
        ProviderSummary(provider: provider, totalTokens: 0, totalRequests: 0,
                        costUSD: nil, lastUpdated: nil, error: nil)
    }
}

// Cursor usage scraped from cursor.com/dashboard/usage
struct CursorSummary: Sendable {
    let includedTokens: Double
    let onDemandTokens: Double
    let lastUpdated: Date?
    let error: String?

    var totalTokens: Double { includedTokens + onDemandTokens }
    var includedFraction: Double {
        totalTokens > 0 ? includedTokens / totalTokens : 1.0
    }

    static let empty = CursorSummary(
        includedTokens: 0, onDemandTokens: 0, lastUpdated: nil, error: nil)
}

nonisolated enum CavemanInstallState: String, Codable, Sendable {
    case active
    case globalInstalled
    case projectSkills
    case missing

    var displayName: String {
        switch self {
        case .active: "Active"
        case .globalInstalled: "Installed"
        case .projectSkills: "Skills only"
        case .missing: "Missing"
        }
    }

    var systemImage: String {
        switch self {
        case .active: "bolt.fill"
        case .globalInstalled: "bolt"
        case .projectSkills: "shippingbox"
        case .missing: "bolt.slash"
        }
    }
}

nonisolated struct CavemanStatus: Sendable {
    let state: CavemanInstallState
    let detail: String
    let detectedPaths: [String]

    var isActive: Bool { state == .active }
    var isInstalled: Bool { state != .missing }

    static let missing = CavemanStatus(
        state: .missing,
        detail: "Caveman not detected",
        detectedPaths: []
    )
}

// Local log entry written by the Claude Code stop hook
nonisolated struct ClaudeLogEntry: Codable, Sendable {
    let timestamp: String
    let provider: String
    let sessionId: String?
    let inputTokens: Int?
    let outputTokens: Int?
    let messages: Int?
    let costUsd: Double?

    enum CodingKeys: String, CodingKey {
        case timestamp, provider
        case sessionId = "session_id"
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case messages
        case costUsd = "cost_usd"
    }
}

enum HistorySource: String, Codable, Sendable {
    case claudeCode
    case cursor
    case agentRouter

    var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .cursor:     "Cursor"
        case .agentRouter: "AgentRouter"
        }
    }

    var systemImage: String {
        switch self {
        case .claudeCode: "brain.head.profile"
        case .cursor:     "cursorarrow.rays"
        case .agentRouter: "point.3.connected.trianglepath.dotted"
        }
    }
}

struct ConversationRecord: Identifiable, Sendable {
    let id: String
    let source: HistorySource
    let title: String
    let summary: String
    let snippet: String
    let projectPath: String?
    let launchURL: URL?
    let messageCount: Int
    let updatedAt: Date
    let indexedText: String

    func matches(_ query: String) -> Bool {
        let terms = query
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        guard !terms.isEmpty else { return true }
        return terms.allSatisfy { indexedText.contains($0) }
    }
}

struct HistoryIndex: Sendable {
    let conversations: [ConversationRecord]
    let error: String?

    static let empty = HistoryIndex(conversations: [], error: nil)
}
