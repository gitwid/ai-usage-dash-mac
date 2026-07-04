import AppKit
import Foundation

protocol ApplicationLaunchLookup: Sendable {
    func urlForApplication(withBundleIdentifier bundleID: String) -> URL?
}

struct WorkspaceLaunchLookup: ApplicationLaunchLookup {
    func urlForApplication(withBundleIdentifier bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }
}

struct AgentLaunchResolver {
    private let lookup: any ApplicationLaunchLookup

    init(lookup: any ApplicationLaunchLookup = WorkspaceLaunchLookup()) {
        self.lookup = lookup
    }

    func launchURL(for id: AgentID) -> URL? {
        switch id {
        case .chatGPT:
            return URL(string: "https://chatgpt.com/")
        case .cursor:
            return firstApplication(bundleIDs: [
                "com.todesktop.230313mzl4w4u92",
                "com.cursor.Cursor",
            ])
        case .claudeCode:
            return firstApplication(bundleIDs: [
                "com.anthropic.claude",
                "com.anthropic.claude-code",
            ])
        case .codex:
            return firstApplication(bundleIDs: [
                "com.openai.chat",
                "com.openai.codex",
            ])
        }
    }

    private func firstApplication(bundleIDs: [String]) -> URL? {
        for bundleID in bundleIDs {
            if let url = lookup.urlForApplication(withBundleIdentifier: bundleID) {
                return url
            }
        }
        return nil
    }
}

struct AgentRegistry {
    private let recommender = AgentRecommender()
    private let launchResolver: AgentLaunchResolver

    init(launchResolver: AgentLaunchResolver = AgentLaunchResolver()) {
        self.launchResolver = launchResolver
    }

    func candidates(for analysis: PromptAnalysis, usage: UsageSnapshot) -> [AgentCandidate] {
        AgentID.allCases.map { id in
            let launchURL = launchResolver.launchURL(for: id)
            let availability = availability(for: id, launchURL: launchURL)
            return recommender.candidate(
                for: id,
                analysis: analysis,
                usage: usage,
                launchURL: launchURL,
                availability: availability
            )
        }
        .sorted { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.id.displayName < rhs.id.displayName
            }
            return lhs.score > rhs.score
        }
    }

    private func availability(for id: AgentID, launchURL: URL?) -> AgentAvailability {
        switch id {
        case .chatGPT:
            return .browser
        case .codex, .claudeCode:
            return launchURL == nil ? .unknown : .available
        case .cursor:
            return launchURL == nil ? .missing : .available
        }
    }
}
