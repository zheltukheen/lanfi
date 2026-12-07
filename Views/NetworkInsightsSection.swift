import SwiftUI

/// WiFi Explorer Pro 3.11-style Network Insights: the security, weak-signal,
/// channel-overlap, busy-primary-channel and Wi-Fi 7 answers, one card each,
/// replacing the flat Issues inspector.
struct NetworkInsightsSection: View {
    let insights: NetworkInsights

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                ForEach(insights.insights) { insight in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
                        Image(systemName: icon(insight.tone))
                            .foregroundColor(color(insight.tone))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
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
                    .foregroundColor(insights.attentionCount > 0 ? AppPalette.warning : .secondary)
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
        case .good: return AppPalette.ok
        case .info: return AppPalette.info
        case .warning: return AppPalette.warning
        case .critical: return AppPalette.danger
        }
    }
}
