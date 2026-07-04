import Foundation

/// Pure agent scoring and recommendation rules. No AppKit or filesystem access.
struct AgentRecommender {
    func candidates(for analysis: PromptAnalysis, usage: UsageSnapshot) -> [AgentCandidate] {
        AgentID.allCases
            .map { candidate(for: $0, analysis: analysis, usage: usage) }
            .sorted { lhs, rhs in
                if lhs.score == rhs.score {
                    return lhs.id.displayName < rhs.id.displayName
                }
                return lhs.score > rhs.score
            }
    }

    func candidate(
        for id: AgentID,
        analysis: PromptAnalysis,
        usage: UsageSnapshot,
        launchURL: URL? = nil,
        availability: AgentAvailability? = nil
    ) -> AgentCandidate {
        let resolvedAvailability = availability ?? Self.defaultAvailability(for: id, launchURL: launchURL)
        var score = baseScore(for: id, category: analysis.category)
        var reasons = baseReasons(for: id, category: analysis.category)
        var warnings: [String] = []

        if analysis.rawTokenEstimate > 6_000 {
            if id == .claudeCode {
                score += 8
                reasons.append("Handles long local context well")
            } else if id == .cursor {
                warnings.append("Large prompts can crowd editor context")
            }
        }

        if analysis.savingsPercent >= 10 {
            reasons.append("Caveman compression saves about \(analysis.savingsPercent)%")
        }

        if id == .cursor, usage.cursorIncludedFraction < 0.15 {
            score -= 12
            warnings.append("Cursor included quota is running low")
        }

        if id == .claudeCode, usage.claudeError != nil {
            warnings.append("Claude usage signal is incomplete")
        }

        if id == .claudeCode, !usage.cavemanStatus.isActive, usage.cavemanStatus.isInstalled {
            warnings.append("Caveman present but not active")
        }

        if id == .codex {
            warnings.append("Codex usage pressure is not tracked yet")
        }

        if resolvedAvailability == .unknown {
            warnings.append("CLI target; prompt will be copied for manual paste")
        }

        if resolvedAvailability == .missing {
            score -= 15
            warnings.append("App not found; prompt will still be copied")
        }

        return AgentCandidate(
            id: id,
            availability: resolvedAvailability,
            launchURL: launchURL,
            score: max(0, min(100, score)),
            reasons: Array(reasons.prefix(3)),
            warnings: warnings
        )
    }

    private func baseScore(for id: AgentID, category: PromptTaskCategory) -> Int {
        switch (id, category) {
        case (_, .empty):
            return 0
        case (.codex, .repoWork):
            return 94
        case (.cursor, .editorEdit):
            return 92
        case (.claudeCode, .longContext):
            return 92
        case (.chatGPT, .writing), (.chatGPT, .explanation):
            return 90
        case (.codex, .general):
            return 78
        case (.claudeCode, .repoWork):
            return 86
        case (.cursor, .repoWork):
            return 78
        case (.chatGPT, .general):
            return 76
        case (.codex, _):
            return 70
        case (.claudeCode, _):
            return 72
        case (.cursor, _):
            return 66
        case (.chatGPT, _):
            return 68
        }
    }

    private func baseReasons(for id: AgentID, category: PromptTaskCategory) -> [String] {
        switch id {
        case .codex:
            return category == .repoWork
                ? ["Best fit for repo work, terminal loops, and tests"]
                : ["Strong for structured multi-step implementation"]
        case .claudeCode:
            return category == .longContext
                ? ["Best fit for long local code and transcript context"]
                : ["Good for local agentic coding sessions"]
        case .cursor:
            return category == .editorEdit
                ? ["Best fit when the task belongs in the active editor"]
                : ["Good for small focused code edits"]
        case .chatGPT:
            return category == .writing || category == .explanation
                ? ["Best fit for explanation, drafting, and broad reasoning"]
                : ["Good for planning outside the local repo"]
        }
    }

    private static func defaultAvailability(for id: AgentID, launchURL: URL?) -> AgentAvailability {
        switch id {
        case .chatGPT:
            return .browser
        case .codex, .claudeCode:
            return launchURL == nil ? .unknown : .available
        case .cursor:
            return launchURL == nil ? .missing : .available
        }
    }
}
