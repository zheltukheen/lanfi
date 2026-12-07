import SwiftUI

struct ProtocolsView: View {
    @ObservedObject var viewModel: AnalyzerViewModel

    private var coverage: ProtocolCoverage {
        ProtocolAnalyzer.coverage(for: viewModel.networks)
    }

    private var selectedProfile: ProtocolProfile? {
        guard let network = viewModel.selectedNetwork else { return nil }
        return ProtocolAnalyzer.profile(for: network, metrics: viewModel.metrics(for: network))
    }

    var body: some View {
        Group {
            if viewModel.selectedNetworkIds.count > 1 {
                MultiNetworkComparisonView(viewModel: viewModel)
            } else if let profile = selectedProfile {
                selectedContent(profile)
            } else {
                overviewContent
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: - Selected network

    private func selectedContent(_ profile: ProtocolProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                protocolHeader(profile)

                if !profile.warnings.isEmpty {
                    warningsView(profile.warnings)
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 300), spacing: DesignToken.Spacing.compact)],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.compact
                ) {
                    ForEach(Array(profile.blocks.enumerated()), id: \.element.id) { index, block in
                        ProtocolBlockCard(block: block, index: index + 1, band: profile.band)
                    }
                }
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private func protocolHeader(_ profile: ProtocolProfile) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                Label("Selected network", systemImage: "cursorarrow.click")
                    .font(.caption2.bold())
                    .foregroundColor(.accentColor)
                HStack(spacing: DesignToken.Spacing.small) {
                    Text(profile.title)
                        .font(Theme.Typography.heading)
                        .lineLimit(1)
                    bandBadge(profile.band)
                }
                Text(profile.subtitle)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                Text(profile.formatLine)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let note = profile.decoderNote {
                    Text(note)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                Text("Protocol blocks")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text("\(profile.blocks.count)")
                    .font(.title2.bold())
                    .foregroundColor(.accentColor)
            }
        }
        .padding(DesignToken.Spacing.medium)
        .appCardSurface(tint: bandColor(profile.band))
    }

    private func warningsView(_ warnings: [String]) -> some View {
        AppBanner(
            Text(warnings.prefix(3).joined(separator: "\n")),
            title: Text("\(warnings.count) protocol warning\(warnings.count == 1 ? "" : "s")"),
            tone: .warning,
            icon: "exclamationmark.triangle",
            actions: { EmptyView() }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - No selection

    private var overviewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("Protocols overview")
                        .font(Theme.Typography.cardTitle)
                    Text(
                        "All \(coverage.networkCount) visible networks are summarised here. Select a row to inspect one network in seven protocol blocks."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }

                HStack(spacing: DesignToken.Spacing.compact) {
                    coverageCard("Networks", value: "\(coverage.networkCount)", tint: .accentColor)
                    coverageCard("6 GHz", value: "\(coverage.sixGHzCount)", tint: AppPalette.info)
                    coverageCard("Wi-Fi 7", value: "\(coverage.wiFi7Count)", tint: AppPalette.info)
                    coverageCard("PMF", value: "\(coverage.pmfCount)", tint: AppPalette.ok)
                    coverageCard(
                        "WPS", value: "\(coverage.wpsCount)",
                        tint: coverage.wpsCount > 0 ? AppPalette.warning : AppPalette.ok)
                    coverageCard(
                        "Open networks",
                        value: "\(coverage.openCount)",
                        tint: coverage.openCount > 0 ? AppPalette.danger : AppPalette.ok
                    )
                }

                HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                    distributionCard(
                        title: "PHY generations",
                        subtitle: "Highest advertised 802.11 mode",
                        values: coverage.generationCounts,
                        tint: AppPalette.info
                    )
                    distributionCard(
                        title: "Security modes",
                        subtitle: "Networks by advertised security",
                        values: coverage.securityCounts,
                        tint: AppPalette.ok
                    )
                    distributionCard(
                        title: "Bands",
                        subtitle: "Observed spectrum",
                        values: coverage.bandCounts,
                        tint: AppPalette.warning
                    )
                }

                AppEmptyState(
                    icon: "square.stack.3d.up",
                    title: Text("Select a network to inspect its protocol blocks"),
                    message: Text(
                        "Radio, security, roaming, spectrum, network format and vendor capabilities are decoded separately."
                    )
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, DesignToken.Layout.contentPadding)
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private func coverageCard(_ title: LocalizedStringKey, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(Theme.Typography.heading)
                .foregroundColor(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignToken.Spacing.small)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control).stroke(
                DesignToken.Surface.border, lineWidth: DesignToken.Stroke.hairline))
    }

    private func distributionCard(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        values: [String: Int],
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text(title).font(.caption.bold())
            Text(subtitle).font(.caption2).foregroundColor(.secondary)
            ForEach(values.sorted { $0.value > $1.value }, id: \.key) { key, count in
                HStack(spacing: DesignToken.Spacing.micro) {
                    Text(key)
                        .font(.caption2)
                        .lineLimit(1)
                    Spacer()
                    Text("\(count)")
                        .font(.caption2.bold())
                        .foregroundColor(tint)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, minHeight: 318, maxHeight: 318, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control).stroke(
                DesignToken.Surface.border, lineWidth: DesignToken.Stroke.hairline))
    }

    private func bandBadge(_ band: WiFiBand) -> some View {
        AppBadge(text: band.label, color: bandColor(band), style: .pill)
    }

    private func bandColor(_ band: WiFiBand) -> Color {
        switch band {
        case .band24: return AppPalette.warning
        case .band5: return AppPalette.info
        case .band6: return AppPalette.info
        case .unknown: return .gray
        }
    }
}

private struct ProtocolBlockCard: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let block: ProtocolBlock
    let index: Int
    let band: WiFiBand

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Text(String(format: "%02d", index))
                    .font(Theme.Typography.codeSmall)
                    .foregroundColor(.secondary)
                Image(systemName: block.systemImage)
                    .foregroundColor(statusColor)
                    .frame(width: DesignToken.Layout.rowIconSlot)
                Text(LocalizedStringKey(block.title))
                    .font(.caption.bold())
                Spacer()
                Circle()
                    .fill(statusColor)
                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            }

            Text(LocalizedStringKey(block.subtitle))
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(2)

            Divider()

            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                ForEach(block.facts.prefix(6)) { fact in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
                        Circle()
                            .fill(factColor(fact.status))
                            .frame(width: DesignToken.Layout.statusDotSmall, height: DesignToken.Layout.statusDotSmall)
                            .padding(.top, DesignToken.Spacing.tight)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(LocalizedStringKey(fact.label))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Text(TechnicalLocalizer.localize(fact.value))
                                .font(.caption)
                                .lineLimit(2)
                            if let detail = fact.detail, !detail.isEmpty {
                                Text(detail)
                                    .font(.caption2)
                                    .foregroundColor(.secondary.opacity(0.8))
                                    .lineLimit(2)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, minHeight: 318, maxHeight: 318, alignment: .topLeading)
        .appCardSurface(tint: statusColor)
        // One VoiceOver stop per block instead of a dozen unlabelled fact dots.
        .accessibilityElement(children: .combine)
    }

    private var statusColor: Color {
        switch block.status {
        case .good: return AppPalette.ok
        case .info: return AppPalette.info
        case .warning: return AppPalette.warning
        case .critical: return AppPalette.danger
        case .unknown: return .gray
        }
    }

    private func factColor(_ status: ProtocolFactStatus) -> Color {
        switch status {
        case .good: return AppPalette.ok
        case .info: return AppPalette.info
        case .warning: return AppPalette.warning
        case .critical: return AppPalette.danger
        case .unknown: return .gray
        }
    }
}
