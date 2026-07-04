import Foundation

struct CavemanService {
    private let homeURL: URL
    private let workspaceURL: URL?
    private let environment: [String: String]

    init(
        homeURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        workspaceURL: URL? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.homeURL = homeURL
        self.workspaceURL = workspaceURL
        self.environment = environment
    }

    func status() -> CavemanStatus {
        let activePaths = existing(paths: [
            homeURL.appendingPathComponent(".claude/.caveman-active").path,
        ])
        if !activePaths.isEmpty {
            return CavemanStatus(
                state: .active,
                detail: "Caveman active for Claude Code",
                detectedPaths: activePaths
            )
        }

        let globalPaths = existing(paths: [
            homeURL.appendingPathComponent(".config/caveman/config.json").path,
            homeURL.appendingPathComponent(".claude/caveman").path,
            homeURL.appendingPathComponent(".claude/commands/caveman.md").path,
            homeURL.appendingPathComponent(".claude/hooks/caveman-mode-tracker.js").path,
        ] + pathExecutableCandidates(named: "caveman"))
        if !globalPaths.isEmpty {
            return CavemanStatus(
                state: .globalInstalled,
                detail: "Caveman installed, but active mode flag not found",
                detectedPaths: globalPaths
            )
        }

        let projectPaths = existing(paths: projectSkillCandidatePaths())
        if !projectPaths.isEmpty {
            return CavemanStatus(
                state: .projectSkills,
                detail: "Caveman skills found locally, but no active/global install detected",
                detectedPaths: projectPaths
            )
        }

        return .missing
    }

    private func projectSkillCandidatePaths() -> [String] {
        projectSkillCandidateRoots().flatMap { root in
            [
                root.appendingPathComponent(".agents/skills/caveman/SKILL.md").path,
                root.appendingPathComponent(".agents/skills/caveman-compress/SKILL.md").path,
                root.appendingPathComponent("skills-lock.json").path,
            ]
        }
    }

    private func projectSkillCandidateRoots() -> [URL] {
        let explicitRoots = [
            workspaceURL,
            environmentURL("PROJECT_DIR"),
            environmentURL("SRCROOT"),
            environmentURL("PWD"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            homeURL.appendingPathComponent("Developer/AIUsageDash", isDirectory: true),
            Bundle.main.resourceURL,
            Bundle.main.bundleURL.deletingLastPathComponent(),
        ]
        .compactMap { $0 }

        return uniqueURLs(explicitRoots + developerProjectRoots())
    }

    private func developerProjectRoots() -> [URL] {
        let developerURL = homeURL.appendingPathComponent("Developer", isDirectory: true)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: developerURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return children.filter { url in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                return false
            }
            return FileManager.default.fileExists(
                atPath: url.appendingPathComponent(".agents/skills/caveman/SKILL.md").path
            )
        }
    }

    private func environmentURL(_ key: String) -> URL? {
        guard let value = environment[key], !value.isEmpty else { return nil }
        return URL(fileURLWithPath: value, isDirectory: true)
    }

    private func uniqueURLs(_ urls: [URL]) -> [URL] {
        var seen: Set<String> = []
        return urls.filter { url in
            let path = url.standardizedFileURL.path
            return seen.insert(path).inserted
        }
    }

    private func pathExecutableCandidates(named executable: String) -> [String] {
        let pathValue = environment["PATH"] ?? ""
        return pathValue
            .split(separator: ":")
            .map { String($0) }
            .map { URL(fileURLWithPath: $0).appendingPathComponent(executable).path }
    }

    private func existing(paths: [String]) -> [String] {
        paths.filter { FileManager.default.fileExists(atPath: $0) }
    }
}
