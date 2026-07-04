import Foundation

nonisolated enum PromptTaskCategory: String, Codable, CaseIterable, Sendable {
    case empty
    case repoWork
    case editorEdit
    case longContext
    case writing
    case explanation
    case general

    var displayName: String {
        switch self {
        case .empty: "Empty"
        case .repoWork: "Repo work"
        case .editorEdit: "Editor edit"
        case .longContext: "Long context"
        case .writing: "Writing"
        case .explanation: "Explanation"
        case .general: "General"
        }
    }
}

nonisolated enum PromptVariant: String, Codable, CaseIterable, Identifiable, Sendable {
    case original
    case caveman

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .original: "Original"
        case .caveman: "Caveman"
        }
    }
}

nonisolated struct PromptAnalysis: Codable, Identifiable, Sendable {
    let id: UUID
    let originalPrompt: String
    let cavemanPrompt: String?
    let rawTokenEstimate: Int
    let cavemanTokenEstimate: Int
    let savingsPercent: Int
    let category: PromptTaskCategory
    let traits: [String]
    let createdAt: Date

    var hasPrompt: Bool {
        !originalPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var cavemanAvailable: Bool {
        guard let cavemanPrompt else { return false }
        return !cavemanPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func prompt(for variant: PromptVariant) -> String {
        switch variant {
        case .original: originalPrompt
        case .caveman: cavemanPrompt ?? ""
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, originalPrompt, cavemanPrompt, rawTokenEstimate, cavemanTokenEstimate
        case savingsPercent, category, traits, createdAt
        case compactPrompt, compactTokenEstimate
    }

    init(
        id: UUID,
        originalPrompt: String,
        cavemanPrompt: String?,
        rawTokenEstimate: Int,
        cavemanTokenEstimate: Int,
        savingsPercent: Int,
        category: PromptTaskCategory,
        traits: [String],
        createdAt: Date
    ) {
        self.id = id
        self.originalPrompt = originalPrompt
        self.cavemanPrompt = cavemanPrompt
        self.rawTokenEstimate = rawTokenEstimate
        self.cavemanTokenEstimate = cavemanTokenEstimate
        self.savingsPercent = savingsPercent
        self.category = category
        self.traits = traits
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        originalPrompt = try container.decode(String.self, forKey: .originalPrompt)
        if let caveman = try container.decodeIfPresent(String.self, forKey: .cavemanPrompt) {
            cavemanPrompt = caveman.isEmpty ? nil : caveman
        } else if let legacy = try container.decodeIfPresent(String.self, forKey: .compactPrompt) {
            cavemanPrompt = legacy.isEmpty ? nil : legacy
        } else {
            cavemanPrompt = nil
        }
        rawTokenEstimate = try container.decode(Int.self, forKey: .rawTokenEstimate)
        if let tokens = try container.decodeIfPresent(Int.self, forKey: .cavemanTokenEstimate) {
            cavemanTokenEstimate = tokens
        } else {
            cavemanTokenEstimate = try container.decodeIfPresent(Int.self, forKey: .compactTokenEstimate) ?? rawTokenEstimate
        }
        savingsPercent = try container.decode(Int.self, forKey: .savingsPercent)
        category = try container.decode(PromptTaskCategory.self, forKey: .category)
        traits = try container.decode([String].self, forKey: .traits)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(originalPrompt, forKey: .originalPrompt)
        try container.encode(cavemanPrompt ?? "", forKey: .cavemanPrompt)
        try container.encode(rawTokenEstimate, forKey: .rawTokenEstimate)
        try container.encode(cavemanTokenEstimate, forKey: .cavemanTokenEstimate)
        try container.encode(savingsPercent, forKey: .savingsPercent)
        try container.encode(category, forKey: .category)
        try container.encode(traits, forKey: .traits)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

nonisolated enum AgentID: String, Codable, CaseIterable, Identifiable, Sendable {
    case codex
    case claudeCode
    case cursor
    case chatGPT

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .codex: "Codex"
        case .claudeCode: "Claude Code"
        case .cursor: "Cursor"
        case .chatGPT: "ChatGPT"
        }
    }

    var systemImage: String {
        switch self {
        case .codex: "terminal"
        case .claudeCode: "brain.head.profile"
        case .cursor: "cursorarrow.rays"
        case .chatGPT: "bubble.left.and.bubble.right"
        }
    }
}

nonisolated enum AgentAvailability: String, Codable, Sendable {
    case available
    case browser
    case unknown
    case missing

    var displayName: String {
        switch self {
        case .available: "Installed"
        case .browser: "Browser"
        case .unknown: "Copy only"
        case .missing: "Missing"
        }
    }
}

nonisolated struct AgentCandidate: Identifiable, Sendable {
    let id: AgentID
    let availability: AgentAvailability
    let launchURL: URL?
    let score: Int
    let reasons: [String]
    let warnings: [String]
}

nonisolated struct UsageSnapshot: Sendable {
    let claudeError: String?
    let cursorError: String?
    let cursorIncludedFraction: Double
    let cavemanStatus: CavemanStatus

    static let empty = UsageSnapshot(
        claudeError: nil,
        cursorError: nil,
        cursorIncludedFraction: 1,
        cavemanStatus: .missing
    )
}

nonisolated struct RouterHistoryRecord: Codable, Identifiable, Sendable {
    let id: UUID
    let originalPrompt: String
    let cavemanPrompt: String?
    let selectedVariant: PromptVariant
    let selectedAgent: AgentID
    let category: PromptTaskCategory
    let rawTokenEstimate: Int
    let cavemanTokenEstimate: Int
    let savingsPercent: Int
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, originalPrompt, cavemanPrompt, selectedVariant, selectedAgent
        case category, rawTokenEstimate, cavemanTokenEstimate, savingsPercent, createdAt
        case compactPrompt, compactTokenEstimate
    }

    init(
        id: UUID,
        originalPrompt: String,
        cavemanPrompt: String?,
        selectedVariant: PromptVariant,
        selectedAgent: AgentID,
        category: PromptTaskCategory,
        rawTokenEstimate: Int,
        cavemanTokenEstimate: Int,
        savingsPercent: Int,
        createdAt: Date
    ) {
        self.id = id
        self.originalPrompt = originalPrompt
        self.cavemanPrompt = cavemanPrompt
        self.selectedVariant = selectedVariant
        self.selectedAgent = selectedAgent
        self.category = category
        self.rawTokenEstimate = rawTokenEstimate
        self.cavemanTokenEstimate = cavemanTokenEstimate
        self.savingsPercent = savingsPercent
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        originalPrompt = try container.decode(String.self, forKey: .originalPrompt)
        if let caveman = try container.decodeIfPresent(String.self, forKey: .cavemanPrompt) {
            cavemanPrompt = caveman.isEmpty ? nil : caveman
        } else if let legacy = try container.decodeIfPresent(String.self, forKey: .compactPrompt) {
            cavemanPrompt = legacy.isEmpty ? nil : legacy
        } else {
            cavemanPrompt = nil
        }
        if let rawVariant = try container.decodeIfPresent(String.self, forKey: .selectedVariant) {
            selectedVariant = rawVariant == "compact" ? .caveman : (PromptVariant(rawValue: rawVariant) ?? .original)
        } else {
            selectedVariant = .original
        }
        selectedAgent = try container.decode(AgentID.self, forKey: .selectedAgent)
        category = try container.decode(PromptTaskCategory.self, forKey: .category)
        rawTokenEstimate = try container.decode(Int.self, forKey: .rawTokenEstimate)
        if let tokens = try container.decodeIfPresent(Int.self, forKey: .cavemanTokenEstimate) {
            cavemanTokenEstimate = tokens
        } else {
            cavemanTokenEstimate = try container.decodeIfPresent(Int.self, forKey: .compactTokenEstimate) ?? rawTokenEstimate
        }
        savingsPercent = try container.decode(Int.self, forKey: .savingsPercent)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(originalPrompt, forKey: .originalPrompt)
        try container.encode(cavemanPrompt ?? "", forKey: .cavemanPrompt)
        try container.encode(selectedVariant, forKey: .selectedVariant)
        try container.encode(selectedAgent, forKey: .selectedAgent)
        try container.encode(category, forKey: .category)
        try container.encode(rawTokenEstimate, forKey: .rawTokenEstimate)
        try container.encode(cavemanTokenEstimate, forKey: .cavemanTokenEstimate)
        try container.encode(savingsPercent, forKey: .savingsPercent)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

enum RouterPreferences {
    private static let saveHistoryKey = "save_router_history"

    static var saveHistory: Bool {
        get {
            if UserDefaults.standard.object(forKey: saveHistoryKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: saveHistoryKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: saveHistoryKey)
        }
    }
}
