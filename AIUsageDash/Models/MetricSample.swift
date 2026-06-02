import Foundation

// MARK: - Unified metric schema (Phase 1)
//
// One envelope type, `MetricSample`, normalizes every source (Claude Code,
// OpenAI, Cursor) into a common time-series. The key design decision is that a
// sample carries one of two DISTINCT measurement axes — they are never flattened
// into each other:
//
//   .cost     — billed tokens + dollars over time. Aggregatable by day/model.
//               Sources: OpenAI Usage/Costs API, Claude Code usage_log.jsonl,
//               Cursor billing dashboard (quota tokens).
//
//   .context  — window-pressure breakdown for a single turn/session: how much
//               of the model's context is system prompt vs tools vs conversation.
//               Estimated, not billed. A per-session SNAPSHOT, not a flow.
//               Source: Cursor composerData.promptTokenBreakdown.
//
// Why one envelope instead of per-source structs: the "single pane of glass"
// requires that the store hold a heterogeneous stream it can filter by source,
// axis, model, and time without knowing each provider's quirks.

nonisolated enum MetricSource: String, Codable, Sendable, CaseIterable {
    case claudeCode
    case openAI
    case cursor

    var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .openAI:     "OpenAI"
        case .cursor:     "Cursor"
        }
    }
}

nonisolated struct MetricSample: Codable, Sendable, Identifiable {
    /// Stable dedupe key. Same logical observation read twice MUST produce the
    /// same id so re-polls collapse; a genuine change MUST produce a new id so
    /// history accumulates. See `makeID`.
    let id: String

    let source: MetricSource

    /// When the underlying event/state occurred (provider's clock). For Cursor
    /// context snapshots this is composer createdAt — which does NOT change as
    /// the breakdown updates, so it cannot be the time axis on its own.
    let occurredAt: Date

    /// When WE read it. This is the real time axis for snapshot sources whose
    /// `occurredAt` is fixed.
    let capturedAt: Date

    /// Model id where known (e.g. "composer-2.5-fast", "gpt-4o"). nil for
    /// org-level rollups that span models.
    let model: String?

    /// Session/composer id where applicable; nil for org/day-level rollups.
    let sessionId: String?

    let measurement: Measurement
}

// MARK: - Measurement axes

nonisolated enum Measurement: Codable, Sendable {
    case cost(CostMeasurement)
    case context(ContextMeasurement)
}

/// Billing / throughput axis.
nonisolated struct CostMeasurement: Codable, Sendable {
    var inputTokens: Int
    var outputTokens: Int
    /// Cache-read/cached-input tokens where the provider reports them separately.
    var cachedTokens: Int?
    var requests: Int
    /// Actual cost when the provider gives it. nil ≠ free — it means "unknown",
    /// which the UI must render distinctly from "$0.00".
    var costUSD: Double?

    var totalTokens: Int { inputTokens + outputTokens }
}

/// Context-composition axis. Mirrors Cursor's promptTokenBreakdown.
nonisolated struct ContextMeasurement: Codable, Sendable {
    var usedTokens: Int
    /// Window size for THIS sample's model — varies (200K, 272K, …), so
    /// "% full" must be computed per sample, never against a global constant.
    var maxTokens: Int
    var categories: [ContextCategory]

    var fractionFull: Double {
        maxTokens > 0 ? Double(usedTokens) / Double(maxTokens) : 0
    }
}

nonisolated struct ContextCategory: Codable, Sendable, Identifiable {
    /// Stable machine id: system_prompt, tools, rules, skills, mcp, subagents,
    /// summarized_conversation, conversation.
    let id: String
    let label: String
    let estimatedTokens: Int
}

// MARK: - Dedupe identity

nonisolated extension MetricSample {
    /// Build the dedupe id from the content that defines "the same observation".
    ///
    /// - cost rollups are keyed by source+model+sessionId+occurredAt (the
    ///   provider's own bucketing is authoritative).
    /// - context snapshots are keyed by source+sessionId+a hash of the
    ///   breakdown, because `occurredAt` is fixed while the breakdown evolves:
    ///   identical re-reads collapse, a changed breakdown appends a new row.
    static func makeID(
        source: MetricSource,
        sessionId: String?,
        occurredAt: Date,
        measurement: Measurement
    ) -> String {
        switch measurement {
        case .cost(let c):
            return "\(source.rawValue)|cost|\(sessionId ?? "-")|\(Int(occurredAt.timeIntervalSince1970))|\(c.inputTokens)-\(c.outputTokens)-\(c.requests)"
        case .context(let ctx):
            let sig = ctx.categories
                .map { "\($0.id):\($0.estimatedTokens)" }
                .joined(separator: ",")
            return "\(source.rawValue)|ctx|\(sessionId ?? "-")|\(ctx.usedTokens)|\(sig.hashValue)"
        }
    }
}
