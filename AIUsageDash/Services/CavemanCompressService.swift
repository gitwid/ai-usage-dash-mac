import Foundation

/// Runs Caveman's installed compress script against a temp file when Caveman is active.
/// No heuristic fallback — detect-only per V1 spec.
struct CavemanCompressService {
    private let homeURL: URL
    private let fileManager: FileManager

    init(
        homeURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) {
        self.homeURL = homeURL
        self.fileManager = fileManager
    }

    func compressPrompt(_ prompt: String, status: CavemanStatus) async -> String? {
        guard status.isActive, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        guard let moduleRoot = compressModuleRoot(from: status) else {
            return nil
        }

        return await Task.detached(priority: .utility) {
            Self.runCompress(prompt: prompt, moduleRoot: moduleRoot, fileManager: fileManager)
        }.value
    }

    /// Returns the `caveman-compress` directory (parent of `scripts/`).
    func compressModuleRoot(from status: CavemanStatus) -> URL? {
        let candidates = status.detectedPaths.compactMap { path -> URL? in
            let url = URL(fileURLWithPath: path)
            if url.lastPathComponent == "compress.py" {
                return url.deletingLastPathComponent().deletingLastPathComponent()
            }
            let moduleRoot = url
                .appendingPathComponent("skills/caveman-compress", isDirectory: true)
            if fileManager.fileExists(atPath: moduleRoot.appendingPathComponent("scripts/compress.py").path) {
                return moduleRoot
            }
            return nil
        }

        if let match = candidates.first {
            return match
        }

        let defaultRoots = [
            homeURL.appendingPathComponent(".claude/plugins/caveman/skills/caveman-compress"),
            homeURL.appendingPathComponent(".claude/caveman/skills/caveman-compress"),
            homeURL.appendingPathComponent(".config/caveman/skills/caveman-compress"),
        ]

        return defaultRoots.first {
            fileManager.fileExists(atPath: $0.appendingPathComponent("scripts/compress.py").path)
        }
    }

    private static func runCompress(
        prompt: String,
        moduleRoot: URL,
        fileManager: FileManager
    ) -> String? {
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent("AIUsageDash-caveman", isDirectory: true)
        do {
            try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let inputURL = tempDir.appendingPathComponent("prompt.md")
            try prompt.write(to: inputURL, atomically: true, encoding: .utf8)

            let process = Process()
            process.currentDirectoryURL = moduleRoot
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["python3", "-m", "scripts.cli", inputURL.path]

            let stderr = Pipe()
            process.standardError = stderr
            process.standardOutput = FileHandle.nullDevice

            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else { return nil }

            let compressed = try String(contentsOf: inputURL, encoding: .utf8)
            let trimmed = compressed.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : compressed
        } catch {
            return nil
        }
    }
}
