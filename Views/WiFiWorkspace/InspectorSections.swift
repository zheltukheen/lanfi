import AppKit
import SwiftUI

struct MultiSelectionInspector: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @State private var bulkAlias = ""
    @State private var bulkNotes = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            HStack {
                Image(systemName: "square.stack.3d.up.fill")
                    .foregroundColor(.accentColor)
                Text("\(viewModel.selectedNetworkIds.count) networks selected")
                    .font(Theme.Typography.cardTitle)
            }
            Text("Use ⌘-click or ⇧-click in the table to extend the selection.")
                .font(.caption)
                .foregroundColor(.secondary)

            let selected = viewModel.selectedNetworks
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                ForEach(selected.prefix(8)) { network in
                    HStack {
                        Text(network.displaySSID).font(.caption).lineLimit(1)
                        Spacer()
                        Text("\(network.signal) dBm").font(.caption2).foregroundColor(.secondary)
                    }
                }
                if selected.count > 8 {
                    Text("+ \(selected.count - 8) more")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .padding(DesignToken.Spacing.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Surface.panel)
            .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))

            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                Text("Comparison").font(.caption.bold())
                NetworkComparisonTable(viewModel: viewModel, networks: selected)
                    .frame(maxHeight: 220)
                    .background(Theme.Surface.panel)
                    .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
            }

            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                Text("Bulk annotation").font(.caption.bold())
                TextField("Alias for all selected", text: $bulkAlias)
                    .textFieldStyle(.roundedBorder)
                TextField("Notes for all selected", text: $bulkNotes)
                    .textFieldStyle(.roundedBorder)
                Button("Apply to \(selected.count) selected") {
                    viewModel.applyBulkAnnotation(
                        alias: bulkAlias, notes: bulkNotes, to: viewModel.selectedNetworkIds
                    )
                }
                .controlSize(.small)
                .disabled(selected.isEmpty)
            }

            HStack {
                Button {
                    viewModel.copySelectedNetworks()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                Button {
                    viewModel.exportSelectedCSV()
                } label: {
                    Label("CSV", systemImage: "tablecells")
                }
                Button {
                    viewModel.exportSelectedJSON()
                } label: {
                    Label("JSON", systemImage: "curlybraces")
                }
            }
            .controlSize(.small)

            Button("Clear Selection") {
                viewModel.setSelection(ids: [], primary: nil)
            }
            .controlSize(.small)
        }
        .padding(DesignToken.Spacing.card)
    }
}

struct QualityInspectorSection: View {
    let metrics: NetworkMetrics
    let recommendation: ChannelRecommendation?

    var body: some View {
        GroupBox("Quality") {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                QualityScoreView(score: metrics.qualityScore)
                ScoreRow(label: "Signal", score: metrics.signalScore)
                if let snr = metrics.snrScore {
                    ScoreRow(label: "SNR", score: snr)
                }
                ScoreRow(label: "Channel congestion", score: metrics.congestionScore)
                ScoreRow(label: "Security", score: metrics.securityScore)
                HStack {
                    Label("\(metrics.overlappingCount) overlapping", systemImage: "dot.radiowaves.left.and.right")
                    Spacer()
                    Label("\(metrics.coChannelCount) co-channel", systemImage: "antenna.radiowaves.left.and.right")
                }
                .font(.caption2)
                .foregroundColor(.secondary)

                if let recommendation {
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "wand.and.stars").foregroundColor(.accentColor)
                        Text(
                            "Band-wide spectrum estimate: channel \(recommendation.channel) · \(recommendation.widthMHz) MHz"
                        )
                        .font(.caption)
                        Spacer()
                        Text("\(recommendation.score)")
                            .font(.caption.bold())
                            .foregroundColor(AppPalette.ok)
                    }
                    Text(
                        "Band-wide ranking; it ignores this router's generation, region and channel plan."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    if recommendation.isPreferredScanningChannel {
                        Label(
                            "PSC channel — active scans probe it, so 6 GHz clients find it",
                            systemImage: "dot.radiowaves.left.and.right"
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                }

                if let issue = metrics.issues.first {
                    HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
                        Image(
                            systemName: issue.severity == .critical
                                ? "xmark.octagon.fill" : "exclamationmark.triangle.fill"
                        )
                        .foregroundColor(issue.severity == .critical ? AppPalette.danger : AppPalette.warning)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(LocalizedStringKey(issue.title)).font(.caption.bold())
                            Text(LocalizedStringKey(issue.detail)).font(.caption2).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .padding(.vertical, DesignToken.Spacing.tight)
            .padding(.horizontal, DesignToken.Spacing.small)
        }
    }
}

struct ChannelAdviceSection: View {
    let advice: ChannelAdvice

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                HStack {
                    Text("Current ch \(advice.currentChannel) · \(advice.currentWidthMHz) MHz")
                        .font(.caption)
                    Spacer()
                    if let score = advice.currentScore {
                        Text("\(score)/100").font(.caption2).foregroundColor(.secondary)
                    }
                }
                if advice.recommendation == nil {
                    Label("No reliable channel advice", systemImage: "questionmark.circle")
                        .font(.caption.bold()).foregroundColor(AppPalette.warning)
                } else if advice.currentScore == nil, let target = advice.recommendation {
                    Label(
                        "Preliminary candidate: channel \(target.channel) · \(target.widthMHz) MHz",
                        systemImage: "questionmark.circle"
                    )
                    .font(.caption.bold()).foregroundColor(AppPalette.warning)
                } else if advice.shouldChange, let target = advice.recommendation {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundColor(AppPalette.warning)
                        Text("Change to channel \(target.channel) · \(target.widthMHz) MHz")
                            .font(.caption.bold())
                        Spacer()
                        Text("\(target.score)/100").font(.caption.bold()).foregroundColor(AppPalette.ok)
                    }
                    if target.isDFS {
                        Label("DFS channel — verify router/region support", systemImage: "exclamationmark.triangle")
                            .font(.caption2).foregroundColor(AppPalette.warning)
                    }
                } else {
                    Label("Keep current channel", systemImage: "checkmark.circle.fill")
                        .font(.caption.bold()).foregroundColor(AppPalette.ok)
                }
                Text(LocalizedStringKey(advice.reason)).font(.caption2).foregroundColor(.secondary)
                if advice.isPreliminary {
                    Label(
                        "Preliminary: region rules or current channel scoring are unknown.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                }
                Text(
                    String(
                        format: String(localized: "Generation: %@ · Region: %@ · %@"),
                        advice.generation.label,
                        advice.regionCode ?? String(localized: "unknown"),
                        advice.basis)
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                if let model = advice.routerModel {
                    Text("Router model: \(model)").font(.caption2).monospaced().textSelection(.enabled)
                }
            }
            .padding(DesignToken.Spacing.tight)
        } label: {
            Label("Advice for this access point", systemImage: "wand.and.stars")
        }
    }
}

struct SignalBadge: View {
    let rssi: Int
    let label: String
    let unit: String

    var color: Color {
        if rssi > -50 {
            return AppPalette.ok
        } else if rssi > -70 {
            return AppPalette.warning
        } else {
            return AppPalette.danger
        }
    }

    var body: some View {
        VStack {
            Text(label)
                .font(Theme.Typography.heading)
                .foregroundColor(color)
            if !unit.isEmpty {
                Text(unit)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(DesignToken.Spacing.small)
        .background(color.opacity(0.1))
        .cornerRadius(DesignToken.Radius.control)
    }
}

struct DetailRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}
