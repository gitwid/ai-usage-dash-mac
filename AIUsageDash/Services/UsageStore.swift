import Foundation

@MainActor
final class UsageStore: ObservableObject {
    @Published var claude: ProviderSummary = .placeholder(.claude)
    @Published var openai: ProviderSummary = .placeholder(.openai)
    @Published var isRefreshing = false
    @Published var lastRefreshed: Date?

    private let claudeService = ClaudeCodeService()
    private let openAIService = OpenAIService()

    func refresh() async {
        isRefreshing = true
        async let c = claudeService.fetchSummary()
        async let o = openAIService.fetchSummary()
        claude = await c
        openai = await o
        lastRefreshed = Date()
        isRefreshing = false
    }
}
