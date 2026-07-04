import AppKit
import Combine
import Foundation

@MainActor
final class RouterStore: ObservableObject {
    @Published var prompt: String = "" {
        didSet { scheduleAnalysis() }
    }
    @Published private(set) var analysis: PromptAnalysis
    @Published private(set) var candidates: [AgentCandidate] = []
    @Published var selectedVariant: PromptVariant = .original
    @Published var selectedAgent: AgentID?
    @Published var actionStatus: String?
    @Published private(set) var isAnalyzingCaveman = false

    private let analyzer = PromptAnalysisService()
    private let registry = AgentRegistry()
    private let historyStore = RouterHistoryStore()
    private var usageSnapshot: UsageSnapshot = .empty
    private var analysisTask: Task<Void, Never>?

    init() {
        let initial = analyzer.analyzeSync("")
        self.analysis = initial
        self.candidates = registry.candidates(for: initial, usage: .empty)
        self.selectedAgent = candidates.first?.id
    }

    func updateUsageSnapshot(_ snapshot: UsageSnapshot) {
        usageSnapshot = snapshot
        scheduleAnalysis()
    }

    func copyAndOpenSelected(saveHistory: Bool = RouterPreferences.saveHistory) async -> Bool {
        guard analysis.hasPrompt else {
            actionStatus = "Add a prompt first"
            return false
        }

        if selectedVariant == .caveman, !analysis.cavemanAvailable {
            actionStatus = "Caveman preview unavailable — activate Caveman or use Original"
            return false
        }

        let agent = selectedCandidate ?? candidates.first
        let variant = selectedVariant
        let promptToCopy = analysis.prompt(for: variant)

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(promptToCopy, forType: .string)

        if let agent {
            if saveHistory {
                await persistHistory(agent: agent.id, variant: variant)
            }
            if let launchURL = agent.launchURL {
                NSWorkspace.shared.open(launchURL)
                actionStatus = "Copied \(variant.displayName) and opened \(agent.id.displayName)"
            } else {
                actionStatus = "Copied \(variant.displayName); \(agent.id.displayName) was not opened"
            }
        } else {
            actionStatus = "Copied \(variant.displayName)"
        }
        return true
    }

    var selectedCandidate: AgentCandidate? {
        guard let selectedAgent else { return candidates.first }
        return candidates.first { $0.id == selectedAgent }
    }

    var availableVariants: [PromptVariant] {
        if analysis.cavemanAvailable {
            return PromptVariant.allCases
        }
        return [.original]
    }

    private func scheduleAnalysis() {
        analysisTask?.cancel()
        let promptSnapshot = prompt
        let usageSnapshot = usageSnapshot

        analysisTask = Task {
            isAnalyzingCaveman = usageSnapshot.cavemanStatus.isActive
            let result = await analyzer.analyze(promptSnapshot, cavemanStatus: usageSnapshot.cavemanStatus)
            guard !Task.isCancelled else { return }
            analysis = result
            candidates = registry.candidates(for: result, usage: usageSnapshot)
            if selectedVariant == .caveman, !result.cavemanAvailable {
                selectedVariant = .original
            } else if result.savingsPercent >= 10, result.cavemanAvailable {
                selectedVariant = .caveman
            }
            actionStatus = nil
            isAnalyzingCaveman = false
            ensureSelectedAgent()
        }
    }

    private func ensureSelectedAgent() {
        if let selectedAgent, candidates.contains(where: { $0.id == selectedAgent }) {
            return
        }
        selectedAgent = candidates.first?.id
    }

    private func persistHistory(agent: AgentID, variant: PromptVariant) async {
        let record = RouterHistoryRecord(
            id: analysis.id,
            originalPrompt: analysis.originalPrompt,
            cavemanPrompt: analysis.cavemanPrompt,
            selectedVariant: variant,
            selectedAgent: agent,
            category: analysis.category,
            rawTokenEstimate: analysis.rawTokenEstimate,
            cavemanTokenEstimate: analysis.cavemanTokenEstimate,
            savingsPercent: analysis.savingsPercent,
            createdAt: analysis.createdAt
        )
        await historyStore.append(record)
    }
}
