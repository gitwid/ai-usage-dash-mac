import Foundation

actor OpenAIService {
    private let baseURL = URL(string: "https://api.openai.com/v1/organization/usage/completions")!

    func fetchSummary() async -> ProviderSummary {
        guard let apiKey = KeychainService.load(key: "openai_api_key"), !apiKey.isEmpty else {
            return ProviderSummary(
                provider: .openai, totalTokens: 0, totalRequests: 0,
                costUSD: nil, lastUpdated: nil, error: "No API key — add one in Settings."
            )
        }

        let startOfMonth = Calendar.current.date(
            from: Calendar.current.dateComponents([.year, .month], from: Date())
        ) ?? Date()
        let startTime = Int(startOfMonth.timeIntervalSince1970)

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "start_time", value: String(startTime)),
            URLQueryItem(name: "bucket_width", value: "1d"),
            URLQueryItem(name: "limit", value: "31"),
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return makeError(.openai, "No HTTP response")
            }
            guard http.statusCode == 200 else {
                let msg = (try? JSONDecoder().decode(OpenAIErrorResponse.self, from: data))?.error.message
                return makeError(.openai, msg ?? "HTTP \(http.statusCode)")
            }

            let result = try JSONDecoder().decode(OpenAIUsageResponse.self, from: data)
            var tokens = 0
            var requests = 0
            for bucket in result.data {
                for r in bucket.results {
                    tokens += r.inputTokens + r.outputTokens
                    requests += r.numModelRequests
                }
            }
            return ProviderSummary(
                provider: .openai, totalTokens: tokens, totalRequests: requests,
                costUSD: nil, lastUpdated: Date(), error: nil
            )
        } catch {
            return makeError(.openai, error.localizedDescription)
        }
    }

    private func makeError(_ provider: Provider, _ message: String) -> ProviderSummary {
        ProviderSummary(provider: provider, totalTokens: 0, totalRequests: 0,
                        costUSD: nil, lastUpdated: nil, error: message)
    }
}

// MARK: - Response models

private struct OpenAIUsageResponse: Decodable {
    let data: [Bucket]
    let hasMore: Bool
    enum CodingKeys: String, CodingKey { case data; case hasMore = "has_more" }
}

private struct Bucket: Decodable {
    let results: [Result]
}

private struct Result: Decodable {
    let inputTokens: Int
    let outputTokens: Int
    let numModelRequests: Int
    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case numModelRequests = "num_model_requests"
    }
}

private struct OpenAIErrorResponse: Decodable {
    struct APIError: Decodable { let message: String }
    let error: APIError
}
