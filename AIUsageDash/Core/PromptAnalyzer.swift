import Foundation

/// Pure prompt analysis: token estimates, task category, and traits. No I/O.
struct PromptAnalyzer {
    func analyze(_ prompt: String, cavemanPrompt: String? = nil) -> PromptAnalysis {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTokens = Self.estimateTokens(trimmed)

        let resolvedCaveman: String?
        if let cavemanPrompt {
            let cavemanTrimmed = cavemanPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            resolvedCaveman = cavemanTrimmed.isEmpty ? nil : cavemanPrompt
        } else {
            resolvedCaveman = nil
        }

        let cavemanTokens = resolvedCaveman.map { Self.estimateTokens($0) } ?? rawTokens
        let savings = rawTokens > 0 && resolvedCaveman != nil
            ? max(0, Int(((Double(rawTokens - cavemanTokens) / Double(rawTokens)) * 100).rounded()))
            : 0

        return PromptAnalysis(
            id: UUID(),
            originalPrompt: prompt,
            cavemanPrompt: resolvedCaveman,
            rawTokenEstimate: rawTokens,
            cavemanTokenEstimate: resolvedCaveman == nil ? rawTokens : cavemanTokens,
            savingsPercent: savings,
            category: Self.category(for: trimmed, estimatedTokens: rawTokens),
            traits: Self.traits(for: trimmed, estimatedTokens: rawTokens),
            createdAt: Date()
        )
    }

    static func estimateTokens(_ text: String) -> Int {
        let count = text.trimmingCharacters(in: .whitespacesAndNewlines).count
        guard count > 0 else { return 0 }
        return max(1, Int(ceil(Double(count) / 4.0)))
    }

    static func category(for prompt: String, estimatedTokens: Int) -> PromptTaskCategory {
        guard !prompt.isEmpty else { return .empty }
        let lower = prompt.lowercased()

        if estimatedTokens > 6_000 || lower.contains("transcript") || lower.contains("conversation history") {
            return .longContext
        }
        if containsAny(lower, ["xcodebuild", "npm test", "pytest", "go test", "fix bug", "build error", "stack trace", "repo", "pull request", "refactor", "curl ", "bash", "powershell"]) {
            return .repoWork
        }
        if containsAny(lower, ["current file", "selection", "inline", "autocomplete", "cursor", "edit this", "rename symbol"]) {
            return .editorEdit
        }
        if containsAny(lower, ["write", "draft", "rewrite", "email", "copy", "blog", "proposal"]) {
            return .writing
        }
        if containsAny(lower, ["explain", "why", "teach", "summarize", "compare"]) {
            return .explanation
        }
        return .general
    }

    static func traits(for prompt: String, estimatedTokens: Int) -> [String] {
        guard !prompt.isEmpty else { return ["Waiting for a prompt"] }
        let lower = prompt.lowercased()
        var traits: [String] = []

        if estimatedTokens > 6_000 { traits.append("Large context") }
        if containsAny(lower, ["test", "build", "compile", "error", "stack trace", "curl ", "bash"]) { traits.append("Needs verification") }
        if containsAny(lower, ["file", "repo", "project", "diff", "commit"]) { traits.append("Repo-aware") }
        if containsAny(lower, ["explain", "summarize", "write", "draft"]) { traits.append("Reasoning/prose") }
        if containsAny(lower, ["current", "selection", "cursor", "inline"]) { traits.append("Editor-local") }

        return traits.isEmpty ? ["General task"] : traits
    }

    private static func containsAny(_ text: String, _ needles: [String]) -> Bool {
        needles.contains { text.contains($0) }
    }
}
