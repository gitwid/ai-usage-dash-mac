import Foundation

actor MetricSampleStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileURL: URL? = nil) {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("AIUsageDash", isDirectory: true)
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("AIUsageDash", isDirectory: true)

        self.fileURL = fileURL ?? baseURL.appendingPathComponent("metric_samples.jsonl")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func appendDeduplicated(_ samples: [MetricSample]) async -> [MetricSample] {
        guard !samples.isEmpty else { return await loadAll() }

        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let existing = await loadAll()
            var seen = Set(existing.map(\.id))
            let newSamples = samples.filter { seen.insert($0.id).inserted }

            guard !newSamples.isEmpty else { return existing }

            let handle: FileHandle
            if FileManager.default.fileExists(atPath: fileURL.path) {
                handle = try FileHandle(forWritingTo: fileURL)
                try handle.seekToEnd()
            } else {
                FileManager.default.createFile(atPath: fileURL.path, contents: nil)
                handle = try FileHandle(forWritingTo: fileURL)
            }
            defer { try? handle.close() }

            for sample in newSamples {
                let data = try encoder.encode(sample)
                try handle.write(contentsOf: data)
                try handle.write(contentsOf: Data("\n".utf8))
            }

            return (existing + newSamples).sorted { $0.capturedAt > $1.capturedAt }
        } catch {
            FileHandle.standardError.write(
                Data("MetricSampleStore append failed: \(error.localizedDescription)\n".utf8)
            )
            return await loadAll()
        }
    }

    func loadAll() async -> [MetricSample] {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }

        var samplesById: [String: MetricSample] = [:]
        for line in content.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let sample = try? decoder.decode(MetricSample.self, from: data) else {
                continue
            }
            samplesById[sample.id] = sample
        }

        return samplesById.values.sorted { $0.capturedAt > $1.capturedAt }
    }
}
