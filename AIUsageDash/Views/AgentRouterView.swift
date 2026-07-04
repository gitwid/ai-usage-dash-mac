import SwiftUI

struct AgentRouterView: View {
    @EnvironmentObject var usageStore: UsageStore
    @StateObject private var routerStore = RouterStore()

    var body: some View {
        HStack(spacing: 0) {
            promptPane
                .frame(minWidth: 520)
            Divider()
            recommendationPane
                .frame(width: 330)
        }
        .frame(minWidth: 880, minHeight: 600)
        .onAppear {
            routerStore.updateUsageSnapshot(usageStore.usageSnapshot)
        }
        .onChange(of: usageStore.cavemanStatus.state) {
            routerStore.updateUsageSnapshot(usageStore.usageSnapshot)
        }
        .onChange(of: usageStore.lastRefreshed) {
            routerStore.updateUsageSnapshot(usageStore.usageSnapshot)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await copyOpenAndReloadHistory() }
                } label: {
                    Label("Copy & Open", systemImage: "arrow.up.forward.app")
                }
                .disabled(!routerStore.analysis.hasPrompt)
            }
        }
    }

    private var promptPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AgentRouter")
                        .font(.title2.weight(.semibold))
                    Text("Paste a task, compare prompt shape, and route it locally.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Token counts are approximate (chars ÷ 4).")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                CavemanStatusBadge(status: usageStore.cavemanStatus)
            }

            TextEditor(text: $routerStore.prompt)
                .font(.body.monospaced())
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    if routerStore.prompt.isEmpty {
                        VStack {
                            HStack {
                                Text("Paste a prompt or task here")
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 16)
                                    .padding(.leading, 14)
                                Spacer()
                            }
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }

            analysisStrip

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Prompt Variant")
                        .font(.headline)
                    Spacer()
                    if routerStore.isAnalyzingCaveman {
                        ProgressView().controlSize(.small)
                    }
                    Picker("", selection: $routerStore.selectedVariant) {
                        ForEach(routerStore.availableVariants) { variant in
                            Text(variant.displayName).tag(variant)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                    .disabled(routerStore.availableVariants.count < 2)
                }

                if !usageStore.cavemanStatus.isActive {
                    Text(cavemanVariantHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ScrollView {
                    Text(variantPreviewText)
                        .font(.callout.monospaced())
                        .foregroundStyle(routerStore.analysis.hasPrompt ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(height: 120)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(18)
    }

    private var variantPreviewText: String {
        let text = routerStore.analysis.prompt(for: routerStore.selectedVariant)
        if !text.isEmpty { return text }
        if routerStore.selectedVariant == .caveman {
            return "Caveman preview appears when Caveman is active and the compress script is available."
        }
        return "The selected prompt variant will appear here."
    }

    private var cavemanVariantHelp: String {
        switch usageStore.cavemanStatus.state {
        case .missing:
            return "Install Caveman to enable compressed previews."
        case .globalInstalled, .projectSkills:
            return "Activate Caveman (e.g. /caveman in Claude Code) to preview compression."
        case .active:
            return ""
        }
    }

    private var analysisStrip: some View {
        HStack(spacing: 12) {
            MetricPill(title: "Raw", value: "\(routerStore.analysis.rawTokenEstimate.formatted()) tok")
            if routerStore.analysis.cavemanAvailable {
                MetricPill(title: "Caveman", value: "\(routerStore.analysis.cavemanTokenEstimate.formatted()) tok")
                MetricPill(title: "Saved", value: "\(routerStore.analysis.savingsPercent)%")
            }
            MetricPill(title: "Task", value: routerStore.analysis.category.displayName)
            Spacer()
        }
    }

    private var recommendationPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recommendation")
                .font(.headline)

            if let status = routerStore.actionStatus {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(routerStore.candidates) { candidate in
                        AgentCandidateCard(
                            candidate: candidate,
                            isSelected: candidate.id == routerStore.selectedAgent
                        ) {
                            routerStore.selectedAgent = candidate.id
                        }
                    }
                }
            }

            Button {
                Task { await copyOpenAndReloadHistory() }
            } label: {
                Label(primaryActionLabel, systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!routerStore.analysis.hasPrompt)

            Link(
                "Caveman install docs",
                destination: URL(string: "https://github.com/JuliusBrussee/caveman/blob/main/INSTALL.md")!
            )
            .font(.caption)
        }
        .padding(18)
    }

    private var primaryActionLabel: String {
        if let selected = routerStore.selectedCandidate?.id.displayName {
            "Copy & Open \(selected)"
        } else {
            "Copy Prompt"
        }
    }

    private func copyOpenAndReloadHistory() async {
        let copied = await routerStore.copyAndOpenSelected()
        guard copied else { return }
        await usageStore.reloadHistoryOnly()
        routerStore.updateUsageSnapshot(usageStore.usageSnapshot)
    }
}

private struct MetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct CavemanStatusBadge: View {
    let status: CavemanStatus

    var body: some View {
        Label("Caveman \(status.state.displayName)", systemImage: status.state.systemImage)
            .font(.caption)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.quaternary, in: Capsule())
            .help(status.detail)
    }

    private var color: Color {
        switch status.state {
        case .active: .green
        case .globalInstalled: .blue
        case .projectSkills: .orange
        case .missing: .secondary
        }
    }
}

private struct AgentCandidateCard: View {
    let candidate: AgentCandidate
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: candidate.id.systemImage)
                        .frame(width: 18)
                    Text(candidate.id.displayName)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(candidate.score)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                }

                HStack {
                    Text(candidate.availability.displayName)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(isSelected ? .blue : .secondary)

                ForEach(candidate.reasons, id: \.self) { reason in
                    Label(reason, systemImage: "checkmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                ForEach(candidate.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                isSelected
                ? Color.accentColor.opacity(0.12)
                : Color.secondary.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor.opacity(0.5) : Color.clear)
            }
        }
        .buttonStyle(.plain)
    }
}
