#!/usr/bin/env swift
//
// extract_cursor_context.swift
//
// Standalone proof-of-path for Phase 1 Cursor capture.
// Reads Cursor's local context/token breakdown WITHOUT screenshotting and
// emits normalized JSON to stdout.
//
// Source (see memory cursor-context-breakdown-source):
//   ~/Library/Application Support/Cursor/User/globalStorage/state.vscdb
//   table cursorDiskKV, key "composerData:<id>", JSON field promptTokenBreakdown
//
// Safety: the live DB is in WAL mode while Cursor runs. We copy the db + -wal
// + -shm into a temp dir and open the COPY read-only, so we never touch or
// lock the file Cursor is actively writing. This is the pattern the real
// CursorService should use.
//
// Run:  swift Tools/extract_cursor_context.swift
//
import Foundation
import SQLite3

let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

// MARK: - Normalized output model

struct ContextCategory: Codable {
    let id: String
    let label: String
    let estimatedTokens: Int
}

struct CursorContextSnapshot: Codable {
    let composerId: String
    let model: String?
    let createdAt: Date?
    let totalUsedTokens: Int
    let maxTokens: Int
    let fractionFull: Double
    let categories: [ContextCategory]
}

// MARK: - Locate source DB

let home = FileManager.default.homeDirectoryForCurrentUser
let dbURL = home.appendingPathComponent(
    "Library/Application Support/Cursor/User/globalStorage/state.vscdb")

guard FileManager.default.fileExists(atPath: dbURL.path) else {
    FileHandle.standardError.write(Data("No Cursor state.vscdb found at \(dbURL.path)\n".utf8))
    exit(1)
}

// MARK: - Safe-copy db + sidecars to a temp dir, open the copy read-only

let tmpDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("aiusagedash-cursor-\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpDir) }

let copyURL = tmpDir.appendingPathComponent("state.vscdb")
for suffix in ["", "-wal", "-shm"] {
    let src = URL(fileURLWithPath: dbURL.path + suffix)
    guard FileManager.default.fileExists(atPath: src.path) else { continue }
    try FileManager.default.copyItem(
        at: src, to: URL(fileURLWithPath: copyURL.path + suffix))
}

var db: OpaquePointer?
guard sqlite3_open_v2(copyURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
    FileHandle.standardError.write(Data("Failed to open db copy read-only\n".utf8))
    exit(1)
}
defer { sqlite3_close(db) }

// MARK: - Query only the rows that carry a breakdown

let sql = """
    SELECT key, value FROM cursorDiskKV
    WHERE key LIKE 'composerData:%' AND value LIKE '%promptTokenBreakdown%';
    """

var stmt: OpaquePointer?
guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
    FileHandle.standardError.write(Data("prepare failed: \(String(cString: sqlite3_errmsg(db)))\n".utf8))
    exit(1)
}
defer { sqlite3_finalize(stmt) }

var snapshots: [CursorContextSnapshot] = []

while sqlite3_step(stmt) == SQLITE_ROW {
    guard let keyC = sqlite3_column_text(stmt, 0),
          let valC = sqlite3_column_text(stmt, 1) else { continue }
    let key = String(cString: keyC)
    let composerId = key.replacingOccurrences(of: "composerData:", with: "")
    let valueData = Data(String(cString: valC).utf8)

    guard let root = try? JSONSerialization.jsonObject(with: valueData) as? [String: Any],
          let breakdown = root["promptTokenBreakdown"] as? [String: Any],
          let cats = breakdown["categories"] as? [[String: Any]] else { continue }

    let used = breakdown["totalUsedTokens"] as? Int ?? 0
    let maxT = breakdown["maxTokens"] as? Int ?? 0
    let model = (root["modelConfig"] as? [String: Any])?["modelName"] as? String
    let createdAt = (root["createdAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }

    let categories = cats.map {
        ContextCategory(
            id: $0["id"] as? String ?? "",
            label: $0["label"] as? String ?? "",
            estimatedTokens: $0["estimatedTokens"] as? Int ?? 0)
    }

    snapshots.append(CursorContextSnapshot(
        composerId: composerId,
        model: model,
        createdAt: createdAt,
        totalUsedTokens: used,
        maxTokens: maxT,
        fractionFull: maxT > 0 ? Double(used) / Double(maxT) : 0,
        categories: categories))
}

snapshots.sort { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }

// MARK: - Emit normalized JSON

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
encoder.dateEncodingStrategy = .iso8601
let out = try encoder.encode(snapshots)
FileHandle.standardOutput.write(out)
FileHandle.standardOutput.write(Data("\n".utf8))
FileHandle.standardError.write(Data("Extracted \(snapshots.count) context snapshots.\n".utf8))
