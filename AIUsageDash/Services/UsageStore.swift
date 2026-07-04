import Combine
import Foundation

@MainActor
final class UsageStore: ObservableObject {
    @Published var claude: ProviderSummary = .placeholder(.claude)
    @Published var openai: ProviderSummary = .placeholder(.openai)
    @Published var cursor: CursorSummary   = .empty
    @Published var history: HistoryIndex   = .empty
    @Published var cavemanStatus: CavemanStatus = .missing
    @Published var isRefreshing = false
    @Published var lastRefreshed: Date?

    private let claudeService  = ClaudeCodeService()
    private let openAIService  = OpenAIService()
    private let cursorService         = CursorService()
    private let cursorContextService  = CursorContextService()
    private let historyService        = HistoryIndexService()
    private let metricSampleStore     = MetricSampleStore()
    private let cavemanService        = CavemanService()

    static let unitTestingDefaultsKey = "AIUsageDashUnitTesting"

    static var isUnitTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || UserDefaults.standard.bool(forKey: unitTestingDefaultsKey)
    }

    var usageSnapshot: UsageSnapshot {
        UsageSnapshot(
            claudeError: claude.error,
            cursorError: cursor.error,
            cursorIncludedFraction: cursor.includedFraction,
            cavemanStatus: cavemanStatus
        )
    }

    func refresh() async {
        guard !Self.isUnitTesting else { return }
        isRefreshing = true
        cavemanStatus = cavemanService.status()

        // Key loaded here on @MainActor, passed into the actor
        let openAIKey = KeychainService.load(key: "openai_api_key") ?? ""

        // Claude, OpenAI, and Cursor context run concurrently on their own actors.
        async let c = claudeService.fetchSummary()
        async let o = openAIService.fetchSummary(apiKey: openAIKey)
        async let contextSamples = cursorContextService.fetchSamples()

        let persistedSamples = await metricSampleStore.appendDeduplicated(contextSamples)
        async let h = historyService.fetchIndex(cursorSamples: persistedSamples)

        claude = await c
        openai = await o
        history = await h

        // Cursor billing runs on MainActor (WKWebView requirement) — sequential is fine.
        cursor = await cursorService.fetchSummary()

        lastRefreshed = Date()
        isRefreshing = false
    }

    /// Reload history and Caveman status without re-scraping providers (used after AgentRouter copy).
    func reloadHistoryOnly() async {
        cavemanStatus = cavemanService.status()
        let samples = await metricSampleStore.loadAll()
        history = await historyService.fetchIndex(cursorSamples: samples)
    }
}
