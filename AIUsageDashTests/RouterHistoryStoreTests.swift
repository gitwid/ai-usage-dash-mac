import XCTest
@testable import AIUsageDash

final class RouterHistoryStoreTests: XCTestCase {
    func testAppendAndReloadDedupesByID() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("router_history.jsonl")
        let store = RouterHistoryStore(fileURL: fileURL)

        let record = RouterHistoryRecord(
            id: UUID(),
            originalPrompt: "Fix auth bug",
            cavemanPrompt: nil,
            selectedVariant: .original,
            selectedAgent: .codex,
            category: .repoWork,
            rawTokenEstimate: 10,
            cavemanTokenEstimate: 10,
            savingsPercent: 0,
            createdAt: Date()
        )

        await store.append(record)
        await store.append(record)

        let loaded = await store.loadRecords()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.originalPrompt, "Fix auth bug")
    }

    func testRouterRecordAppearsInHistorySearch() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("router_history.jsonl")
        let store = RouterHistoryStore(fileURL: fileURL)

        let record = RouterHistoryRecord(
            id: UUID(),
            originalPrompt: "unique-router-search-token xyz123",
            cavemanPrompt: nil,
            selectedVariant: .original,
            selectedAgent: .chatGPT,
            category: .explanation,
            rawTokenEstimate: 20,
            cavemanTokenEstimate: 20,
            savingsPercent: 0,
            createdAt: Date()
        )
        await store.append(record)

        let historyService = HistoryIndexService(routerHistoryStore: store)
        let index = await historyService.fetchIndex(limit: 12, cursorSamples: [])

        let routerRecord = index.conversations.first { $0.source == .agentRouter }
        XCTAssertNotNil(routerRecord)
        XCTAssertTrue(routerRecord?.matches("xyz123") ?? false)
    }
}
