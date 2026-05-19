import SwiftUI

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
                if summary.provider == .cursor {
                    Text("No individual usage API")
                } else if let err = summary.error {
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
        if summary.provider == .cursor {
            Button("Open") {
                NSWorkspace.shared.open(URL(string: "https://cursor.com/settings")!)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        } else if summary.error == nil && summary.totalTokens > 0 {
            VStack(alignment: .trailing, spacing: 2) {
                Text(summary.totalTokens.formatted())
                    .font(.subheadline).fontWeight(.semibold)
                    .monospacedDigit()
                if let cost = summary.costUSD {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("this month")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var accentColor: Color {
        switch summary.provider {
        case .claude:  Color(hex: "#D97706")
        case .openai:  Color(hex: "#10B981")
        case .cursor:  Color(hex: "#3B82F6")
        }
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
