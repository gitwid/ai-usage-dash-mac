import Foundation

actor RouterHistoryStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileURL: URL? = nil) {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("AIUsageDash", isDirectory: true)
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("AIUsageDash", isDirectory: true)

        self.fileURL = fileURL ?? baseURL.appendingPathComponent("router_history.jsonl")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func append(_ record: RouterHistoryRecord) async {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let handle: FileHandle
            if FileManager.default.fileExists(atPath: fileURL.path) {
                handle = try FileHandle(forWritingTo: fileURL)
                try handle.seekToEnd()
            } else {
                FileManager.default.createFile(atPath: fileURL.path, contents: nil)
                handle = try FileHandle(forWritingTo: fileURL)
            }
            defer { try? handle.close() }

            try handle.write(contentsOf: encoder.encode(record))
            try handle.write(contentsOf: Data("\n".utf8))
        } catch {
            FileHandle.standardError.write(
                Data("RouterHistoryStore append failed: \(error.localizedDescription)\n".utf8)
            )
        }
    }

    func loadRecords(limit: Int = 20) async -> [RouterHistoryRecord] {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }

        var recordsById: [UUID: RouterHistoryRecord] = [:]
        for line in content.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let record = try? decoder.decode(RouterHistoryRecord.self, from: data) else {
                continue
            }
            recordsById[record.id] = record
        }

        return Array(recordsById.values)
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(limit)
            .map { $0 }
    }
}
