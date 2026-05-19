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

struct ProviderSummary {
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

struct ClaudeLogEntry: Codable {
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
