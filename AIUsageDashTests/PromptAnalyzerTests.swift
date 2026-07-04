import XCTest
@testable import AIUsageDash

final class PromptAnalyzerTests: XCTestCase {
    private let analyzer = PromptAnalyzer()

    func testEmptyPrompt() {
        let result = analyzer.analyze("")
        XCTAssertEqual(result.category, .empty)
        XCTAssertEqual(result.rawTokenEstimate, 0)
        XCTAssertEqual(result.savingsPercent, 0)
        XCTAssertFalse(result.cavemanAvailable)
    }

    func testShortCodingPrompt() {
        let prompt = "Fix bug in auth middleware — build error on token expiry check"
        let result = analyzer.analyze(prompt)
        XCTAssertEqual(result.category, .repoWork)
        XCTAssertGreaterThan(result.rawTokenEstimate, 0)
        XCTAssertTrue(result.traits.contains("Needs verification"))
    }

    func testLongPastedContext() {
        let prompt = "conversation history\n" + String(repeating: "context line with transcript data\n", count: 800)
        let result = analyzer.analyze(prompt)
        XCTAssertEqual(result.category, .longContext)
        XCTAssertGreaterThan(result.rawTokenEstimate, 6_000)
    }

    func testBuildPrompt() {
        let prompt = "Run npm test and fix the failing xcodebuild step"
        let result = analyzer.analyze(prompt)
        XCTAssertEqual(result.category, .repoWork)
    }

    func testWritingPrompt() {
        let prompt = "Draft a blog post explaining our pricing strategy"
        let result = analyzer.analyze(prompt)
        XCTAssertEqual(result.category, .writing)
    }

    func testSavingsNeverNegativeWithCaveman() {
        let prompt = "Please could you fix this bug in the repo"
        let compressed = "Fix bug in repo"
        let result = analyzer.analyze(prompt, cavemanPrompt: compressed)
        XCTAssertGreaterThanOrEqual(result.savingsPercent, 0)
        XCTAssertLessThanOrEqual(result.savingsPercent, 100)
        XCTAssertLessThanOrEqual(result.cavemanTokenEstimate, result.rawTokenEstimate)
    }

    func testNoCavemanWhenInactive() {
        let result = analyzer.analyze("hello world", cavemanPrompt: nil)
        XCTAssertFalse(result.cavemanAvailable)
        XCTAssertEqual(result.savingsPercent, 0)
    }

    func testTokenEstimateUsesCharHeuristic() {
        XCTAssertEqual(PromptAnalyzer.estimateTokens("abcd"), 1)
        XCTAssertEqual(PromptAnalyzer.estimateTokens("a"), 1)
        XCTAssertEqual(PromptAnalyzer.estimateTokens(""), 0)
    }
}
