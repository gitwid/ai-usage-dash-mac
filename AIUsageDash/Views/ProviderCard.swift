import SwiftUI

// MARK: - Generic provider card (Claude / OpenAI)

struct ProviderCard: View {
    let summary: ProviderSummary

    var body: some View {
        HStack(spacing: 12) {
            iconView
            infoView
            Spacer()
            trailingView
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var iconView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(accentColor.opacity(0.15))
                .frame(width: 36, height: 36)
            Image(systemName: summary.provider.systemImage)
                .foregroundStyle(accentColor)
                .font(.system(size: 16))
        }
    }

    private var infoView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.provider.displayName)
                .font(.subheadline).fontWeight(.medium)
            Group {
                if let err = summary.error {
                    Text(err).lineLimit(2)
                } else {
                    Text("\(summary.totalRequests) sessions · \(summary.totalTokens.formatted()) tokens")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var trailingView: some View {
        if summary.error == nil && summary.totalTokens > 0 {
            VStack(alignment: .trailing, spacing: 2) {
                Text(summary.totalTokens.formatted())
                    .font(.subheadline).fontWeight(.semibold)
                    .monospacedDigit()
                if let cost = summary.costUSD {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("this month")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var accentColor: Color {
        switch summary.provider {
        case .claude: Color(hex: "#D97706")
        case .openai: Color(hex: "#10B981")
        case .cursor: Color(hex: "#3B82F6")
        }
    }
}

// MARK: - Cursor card (bar graph)

struct CursorCard: View {
    let summary: CursorSummary

    var body: some View {
        HStack(spacing: 12) {
            iconView
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Cursor")
                        .font(.subheadline).fontWeight(.medium)
                    Spacer()
                    openButton
                }
                subtitleView
                if summary.error == nil && summary.totalTokens > 0 {
                    barGraph
                    legend
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var iconView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(hex: "#3B82F6").opacity(0.15))
                .frame(width: 36, height: 36)
            Image(systemName: "cursorarrow.rays")
                .foregroundStyle(Color(hex: "#3B82F6"))
                .font(.system(size: 16))
        }
    }

    @ViewBuilder
    private var subtitleView: some View {
        if let err = summary.error {
            Text(err)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        } else if summary.totalTokens > 0 {
            Text("\(formatTokens(summary.totalTokens)) tokens this period")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var barGraph: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                // Green = included in plan
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.green)
                    .frame(width: max(4, geo.size.width * summary.includedFraction - 2))

                // Orange = on-demand / paid
                if summary.onDemandTokens > 0 {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.orange)
                }
            }
        }
        .frame(height: 8)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendDot(color: .green,  label: "Included \(formatTokens(summary.includedTokens))")
            if summary.onDemandTokens > 0 {
                legendDot(color: .orange, label: "On-demand \(formatTokens(summary.onDemandTokens))")
            }
            Spacer()
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var openButton: some View {
        Button("Open") {
            NSWorkspace.shared.open(URL(string: "https://cursor.com/dashboard/usage")!)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
    }

    private func formatTokens(_ t: Double) -> String {
        if t >= 1_000_000 { return String(format: "%.1fm", t / 1_000_000) }
        if t >= 1_000     { return String(format: "%.0fk", t / 1_000) }
        return String(format: "%.0f", t)
    }
}

// MARK: - Hex color helper

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double(int & 0xFF)          / 255
        self.init(red: r, green: g, blue: b)
    }
}
