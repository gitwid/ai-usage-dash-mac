import XCTest
@testable import AIUsageDash

final class AgentRecommenderTests: XCTestCase {
    private let recommender = AgentRecommender()
    private let analyzer = PromptAnalyzer()

    func testRepoWorkRanksCodexHighest() {
        let analysis = analyzer.analyze("Run npm test and fix build errors in the repo")
        let ranked = recommender.candidates(for: analysis, usage: .empty)
        XCTAssertEqual(ranked.first?.id, .codex)
    }

    func testEditorPromptRanksCursorHighest() {
        let analysis = analyzer.analyze("Edit this selection inline in the current file")
        let ranked = recommender.candidates(for: analysis, usage: .empty)
        XCTAssertEqual(ranked.first?.id, .cursor)
    }

    func testLongContextRanksClaudeCodeHighest() {
        let prompt = String(repeating: "transcript line\n", count: 500)
        let analysis = analyzer.analyze(prompt)
        let ranked = recommender.candidates(for: analysis, usage: .empty)
        XCTAssertEqual(ranked.first?.id, .claudeCode)
    }

    func testExplanationRanksChatGPTHighest() {
        let analysis = analyzer.analyze("Explain why microservices might be a bad fit here")
        let ranked = recommender.candidates(for: analysis, usage: .empty)
        XCTAssertEqual(ranked.first?.id, .chatGPT)
    }

    func testLowCursorQuotaReducesScore() {
        let analysis = analyzer.analyze("Edit this selection inline")
        let healthy = recommender.candidate(
            for: .cursor,
            analysis: analysis,
            usage: .empty,
            launchURL: URL(fileURLWithPath: "/Applications/Cursor.app"),
            availability: .available
        )
        let pressured = recommender.candidate(
            for: .cursor,
            analysis: analysis,
            usage: UsageSnapshot(
                claudeError: nil,
                cursorError: nil,
                cursorIncludedFraction: 0.05,
                cavemanStatus: .missing
            ),
            launchURL: URL(fileURLWithPath: "/Applications/Cursor.app"),
            availability: .available
        )
        XCTAssertLessThan(pressured.score, healthy.score)
        XCTAssertTrue(pressured.warnings.contains(where: { $0.contains("quota") }))
    }

    func testMissingAppAddsWarning() {
        let analysis = analyzer.analyze("hello")
        let candidate = recommender.candidate(
            for: .cursor,
            analysis: analysis,
            usage: .empty,
            launchURL: nil,
            availability: .missing
        )
        XCTAssertTrue(candidate.warnings.contains(where: { $0.contains("not found") }))
    }

    func testCodexUsageUnknownWarning() {
        let analysis = analyzer.analyze("fix repo bug")
        let candidate = recommender.candidate(
            for: .codex,
            analysis: analysis,
            usage: .empty,
            launchURL: nil,
            availability: .unknown
        )
        XCTAssertTrue(candidate.warnings.contains(where: { $0.contains("not tracked") }))
    }
}
