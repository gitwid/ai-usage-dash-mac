import Foundation

actor OpenAIService {

    // Older per-day endpoint — works with standard project keys (sk-proj-...)
    private let baseURL = "https://api.openai.com/v1/usage"

    func fetchSummary(apiKey: String) async -> ProviderSummary {
        guard !apiKey.isEmpty else {
            return makeError(.openai, "No API key — add one in Settings.")
        }

        let calendar = Calendar.current
        let now = Date()
        let startOfMonth = calendar.date(
            from: calendar.dateComponents([.year, .month], from: now)) ?? now

        // Build list of dates from start of month → today
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        var dates: [String] = []
        var cursor = startOfMonth
        while cursor <= now {
            dates.append(formatter.string(from: cursor))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? now
        }

        // Fetch all days in parallel
        var totalContext = 0
        var totalGenerated = 0
        var totalRequests = 0
        var anySuccess = false
        var lastError: String? = nil

        await withTaskGroup(of: DayResult.self) { group in
            for dateStr in dates {
                group.addTask {
                    await self.fetchDay(apiKey: apiKey, date: dateStr)
                }
            }
            for await result in group {
                switch result {
                case .success(let c, let g, let r):
                    totalContext    += c
                    totalGenerated  += g
                    totalRequests   += r
                    anySuccess = true
                case .failure(let msg):
                    lastError = msg
                }
            }
        }

        if !anySuccess, let err = lastError {
            return makeError(.openai, err)
        }

        return ProviderSummary(
            provider: .openai,
            totalTokens: totalContext + totalGenerated,
            totalRequests: totalRequests,
            costUSD: nil,
            lastUpdated: Date(),
            error: nil
        )
    }

    // MARK: - Per-day fetch

    private enum DayResult: Sendable {
        case success(context: Int, generated: Int, requests: Int)
        case failure(String)
    }

    private func fetchDay(apiKey: String, date: String) async -> DayResult {
        guard let url = URL(string: "\(baseURL)?date=\(date)") else {
            return .failure("Bad URL for \(date)")
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure("No HTTP response")
            }
            guard http.statusCode == 200 else {
                let body = String(data: data, encoding: .utf8)?
                    .prefix(200).description ?? "no body"
                return .failure("HTTP \(http.statusCode): \(body)")
            }
            let parsed = try JSONDecoder().decode(OpenAIUsageDay.self, from: data)
            let ctx  = parsed.data.reduce(0) { $0 + $1.nContextTokensTotal }
            let gen  = parsed.data.reduce(0) { $0 + $1.nGeneratedTokensTotal }
            let reqs = parsed.data.reduce(0) { $0 + $1.nRequests }
            return .success(context: ctx, generated: gen, requests: reqs)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func makeError(_ provider: Provider, _ message: String) -> ProviderSummary {
        ProviderSummary(provider: provider, totalTokens: 0, totalRequests: 0,
                        costUSD: nil, lastUpdated: nil, error: message)
    }
}

// MARK: - Response models

private nonisolated struct OpenAIUsageDay: Decodable, Sendable {
    let data: [ModelUsage]
}

private nonisolated struct ModelUsage: Decodable, Sendable {
    let nRequests: Int
    let nContextTokensTotal: Int
    let nGeneratedTokensTotal: Int

    enum CodingKeys: String, CodingKey {
        case nRequests              = "n_requests"
        case nContextTokensTotal    = "n_context_tokens_total"
        case nGeneratedTokensTotal  = "n_generated_tokens_total"
    }
}
