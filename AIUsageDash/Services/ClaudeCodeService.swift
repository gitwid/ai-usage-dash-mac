import Foundation

actor ClaudeCodeService {
    private let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/usage_log.jsonl")

    func fetchSummary() async -> ProviderSummary {
        guard FileManager.default.fileExists(atPath: logURL.path) else {
            return ProviderSummary(
                provider: .claude, totalTokens: 0, totalRequests: 0,
                costUSD: nil, lastUpdated: nil,
                error: "Hook not yet triggered — start a Claude Code session to begin logging."
            )
        }

        guard let content = try? String(contentsOf: logURL, encoding: .utf8) else {
            return ProviderSummary(
                provider: .claude, totalTokens: 0, totalRequests: 0,
                costUSD: nil, lastUpdated: nil, error: "Could not read usage log."
            )
        }

        let startOfMonth = Calendar.current.date(
            from: Calendar.current.dateComponents([.year, .month], from: Date())
        ) ?? Date()

        let formatter = ISO8601DateFormatter()
        let decoder = JSONDecoder()

        var totalTokens = 0
        var totalRequests = 0
        var totalCost = 0.0
        var hasCost = false

        for line in content.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let entry = try? decoder.decode(ClaudeLogEntry.self, from: data),
                  let date = formatter.date(from: entry.timestamp),
                  date >= startOfMonth else { continue }

            totalTokens += (entry.inputTokens ?? 0) + (entry.outputTokens ?? 0)
            totalRequests += 1
            if let cost = entry.costUsd {
                totalCost += cost
                hasCost = true
            }
        }

        return ProviderSummary(
            provider: .claude,
            totalTokens: totalTokens,
            totalRequests: totalRequests,
            costUSD: hasCost ? totalCost : nil,
            lastUpdated: Date(),
            error: nil
        )
    }
}
