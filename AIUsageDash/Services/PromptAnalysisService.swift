import Foundation

struct PromptAnalysisService {
    private let analyzer = PromptAnalyzer()
    private let cavemanCompressor = CavemanCompressService()

    func analyze(_ prompt: String, cavemanStatus: CavemanStatus) async -> PromptAnalysis {
        if cavemanStatus.isActive {
            let compressed = await cavemanCompressor.compressPrompt(prompt, status: cavemanStatus)
            return analyzer.analyze(prompt, cavemanPrompt: compressed)
        }
        return analyzer.analyze(prompt, cavemanPrompt: nil)
    }

    func analyzeSync(_ prompt: String) -> PromptAnalysis {
        analyzer.analyze(prompt, cavemanPrompt: nil)
    }
}
