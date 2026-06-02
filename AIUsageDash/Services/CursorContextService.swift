import Foundation
import SQLite3

// Promotes Tools/extract_cursor_context.swift into the app. Reads Cursor's
// per-session context-composition breakdown from its local SQLite store and
// emits `.context` MetricSamples — no screenshotting, no network.
//
// Safety discipline (mandatory — the source DB is live and ~216 MB in WAL mode):
// we copy state.vscdb + its -wal/-shm sidecars to a temp dir and open the COPY
// read-only. We never open, lock, or write the file Cursor is using.
//
// The standalone Tools/extract_cursor_context.swift remains the oracle: this
// service must produce the same breakdown it does for the same DB.
actor CursorContextService {
    private let dbURL: URL

    init(dbURL: URL? = nil) {
        self.dbURL = dbURL ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Library/Application Support/Cursor/User/globalStorage/state.vscdb")
    }

    /// Whether the Cursor store exists on this machine.
    var isAvailable: Bool {
        FileManager.default.fileExists(atPath: dbURL.path)
    }

    /// Read all composer sessions that carry a context breakdown.
    /// Returns `[]` (never throws) so a missing/locked Cursor install degrades
    /// gracefully rather than taking down a refresh cycle.
    func fetchSamples() async -> [MetricSample] {
        guard isAvailable else { return [] }
        let capturedAt = Date()
        do {
            let copyURL = try makeSafeCopy()
            defer { try? FileManager.default.removeItem(at: copyURL.deletingLastPathComponent()) }
            return try read(from: copyURL, capturedAt: capturedAt)
        } catch {
            FileHandle.standardError.write(
                Data("CursorContextService: \(error.localizedDescription)\n".utf8))
            return []
        }
    }

    // MARK: - Safe copy

    /// Copies the db and its WAL/SHM sidecars into a fresh temp dir and returns
    /// the copied db URL. Caller deletes the enclosing dir.
    private func makeSafeCopy() throws -> URL {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiusagedash-cursor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let copyURL = tmpDir.appendingPathComponent("state.vscdb")
        for suffix in ["", "-wal", "-shm"] {
            let src = URL(fileURLWithPath: dbURL.path + suffix)
            guard FileManager.default.fileExists(atPath: src.path) else { continue }
            try FileManager.default.copyItem(
                at: src, to: URL(fileURLWithPath: copyURL.path + suffix))
        }
        return copyURL
    }

    // MARK: - SQLite read

    private enum ReadError: LocalizedError {
        case open(String)
        case prepare(String)
        var errorDescription: String? {
            switch self {
            case .open(let m):    "open failed: \(m)"
            case .prepare(let m): "prepare failed: \(m)"
            }
        }
    }

    private func read(from url: URL, capturedAt: Date) throws -> [MetricSample] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(db)
            throw ReadError.open(msg)
        }
        defer { sqlite3_close(db) }

        let sql = """
            SELECT key, value FROM cursorDiskKV
            WHERE key LIKE 'composerData:%' AND value LIKE '%promptTokenBreakdown%';
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ReadError.prepare(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }

        var samples: [MetricSample] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let keyC = sqlite3_column_text(stmt, 0),
                  let valC = sqlite3_column_text(stmt, 1) else { continue }
            let composerId = String(cString: keyC)
                .replacingOccurrences(of: "composerData:", with: "")
            let valueData = Data(String(cString: valC).utf8)
            if let sample = Self.makeSample(
                composerId: composerId, valueData: valueData, capturedAt: capturedAt) {
                samples.append(sample)
            }
        }
        return samples
    }

    // MARK: - Parse one composerData row → MetricSample(.context)

    private static func makeSample(
        composerId: String, valueData: Data, capturedAt: Date
    ) -> MetricSample? {
        guard let root = try? JSONSerialization.jsonObject(with: valueData) as? [String: Any],
              let breakdown = root["promptTokenBreakdown"] as? [String: Any],
              let cats = breakdown["categories"] as? [[String: Any]] else { return nil }

        let categories = cats.map {
            ContextCategory(
                id: $0["id"] as? String ?? "",
                label: $0["label"] as? String ?? "",
                estimatedTokens: $0["estimatedTokens"] as? Int ?? 0)
        }
        let context = ContextMeasurement(
            usedTokens: breakdown["totalUsedTokens"] as? Int ?? 0,
            maxTokens: breakdown["maxTokens"] as? Int ?? 0,
            categories: categories)

        let model = (root["modelConfig"] as? [String: Any])?["modelName"] as? String
        // composer createdAt is epoch ms; it is fixed across breakdown updates.
        let occurredAt = (root["createdAt"] as? Double)
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? capturedAt

        let measurement = Measurement.context(context)
        let id = MetricSample.makeID(
            source: .cursor, sessionId: composerId,
            occurredAt: occurredAt, measurement: measurement)

        return MetricSample(
            id: id, source: .cursor, occurredAt: occurredAt, capturedAt: capturedAt,
            model: model, sessionId: composerId, measurement: measurement)
    }
}
