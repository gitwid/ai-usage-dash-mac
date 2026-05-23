import Combine
import Foundation

@MainActor
final class UsageStore: ObservableObject {
    @Published var claude: ProviderSummary = .placeholder(.claude)
    @Published var openai: ProviderSummary = .placeholder(.openai)
    @Published var cursor: CursorSummary   = .empty
    @Published var history: HistoryIndex   = .empty
    @Published var isRefreshing = false
    @Published var lastRefreshed: Date?

    private let claudeService  = ClaudeCodeService()
    private let openAIService  = OpenAIService()
    private let cursorService  = CursorService()
    private let historyService = HistoryIndexService()

    func refresh() async {
        isRefreshing = true

        // Key loaded here on @MainActor, passed into the actor
        let openAIKey = KeychainService.load(key: "openai_api_key") ?? ""

        // Claude + OpenAI run concurrently on their own actors
        async let c = claudeService.fetchSummary()
        async let o = openAIService.fetchSummary(apiKey: openAIKey)
        async let h = historyService.fetchIndex()
        claude = await c
        openai = await o
        history = await h

        // Cursor runs on MainActor (WKWebView requirement) — sequential is fine
        cursor = await cursorService.fetchSummary()

        lastRefreshed = Date()
        isRefreshing = false
    }
}
