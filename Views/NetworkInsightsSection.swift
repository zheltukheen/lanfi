import SwiftUI

/// WiFi Explorer Pro 3.11-style Network Insights: the security, weak-signal,
/// channel-overlap, busy-primary-channel and Wi-Fi 7 answers, one card each,
/// replacing the flat Issues inspector.
struct NetworkInsightsSection: View {
    let insights: NetworkInsights

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(insights.insights) { insight in
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: icon(insight.tone))
                            .foregroundColor(color(insight.tone))
                            .frame(width: 14)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(insight.title)
                                .font(.caption.bold())
                            Text(insight.detail)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(DesignToken.Spacing.tight)
        } label: {
            HStack {
                Label("Network Insights", systemImage: "sparkle.magnifyingglass")
                Spacer()
                Text("\(insights.attentionCount)")
                    .font(.caption2)
                    .foregroundColor(insights.attentionCount > 0 ? .orange : .secondary)
            }
        }
    }

    private func icon(_ tone: NetworkInsights.Tone) -> String {
        switch tone {
        case .good: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    private func color(_ tone: NetworkInsights.Tone) -> Color {
        switch tone {
        case .good: return .green
        case .info: return .blue
        case .warning: return .orange
        case .critical: return .red
        }
    }
}
