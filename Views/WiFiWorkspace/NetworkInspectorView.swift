import AppKit
import SwiftUI
import LanFiCore

struct NetworkInspectorView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    /// G24: the access point the radar sheet is following, if any.
    @State private var radarTarget: RadarTarget?

    private var liveBSSID: String? {
        #if DEBUG
            if viewModel.isDemoSeeded { return nil }
        #endif
        return viewModel.loadedSession == nil ? viewModel.currentConnectedBSSID : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Network Details").font(Theme.Typography.cardTitle)
                Spacer()
                Button {
                    guard let network = viewModel.selectedNetwork else { return }
                    radarTarget = RadarTarget(
                        bssid: network.bssid, ssid: viewModel.displayName(for: network))
                } label: {
                    Label("Radar", systemImage: "dot.radiowaves.left.and.right")
                }
                .controlSize(.small)
                .disabled((viewModel.selectedNetwork?.bssid.isEmpty ?? true))
                .help("Track this access point with the radar")
            }
            .padding()
            .background(Material.bar)

            Divider()

            // The Link block stays pinned above the scrolling detail sections so
            // live rate/signal is always visible while editing notes or specs.
            if viewModel.selectedNetworkIds.count == 1, let pinned = viewModel.selectedNetwork,
                LinkTelemetryPresentation.matches(pinned.bssid, connectedTo: liveBSSID)
            {
                LinkInspectorSection(network: pinned)
                    .id(pinned.bssid)
                    .padding(.horizontal, DesignToken.Spacing.medium)
                    .padding(.vertical, DesignToken.Spacing.small)
                Divider()
            }

            ScrollView {
                if viewModel.selectedNetworkIds.count > 1 {
                    MultiSelectionInspector(viewModel: viewModel)
                } else if let network = viewModel.selectedNetwork {
                    let connected =
                        viewModel.loadedSession == nil
                        && LinkTelemetryPresentation.matches(
                            network.bssid, connectedTo: viewModel.currentConnectedBSSID)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {

                        // Header
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                                Text(viewModel.displayName(for: network))
                                    .font(Theme.Typography.pageTitle)
                                    .foregroundColor(
                                        connected ? .accentColor : .primary
                                    )
                                    .lineLimit(2)

                                HStack {
                                    Text(network.bssid.isEmpty ? "-" : network.bssid)
                                        .font(.caption).monospaced()
                                        .padding(DesignToken.Spacing.tight)
                                        .background(Color.gray.opacity(0.1))
                                        .cornerRadius(DesignToken.Radius.badge)
                                        .textSelection(.enabled)

                                    if connected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(AppPalette.ok)
                                            .help("Currently Connected")
                                    }
                                }
                            }
                            Spacer()
                            SignalBadge(
                                rssi: network.signal,
                                label: viewModel.formatSignal(network.signal),
                                unit: viewModel.signalDisplayMode == .dbm ? "dBm" : ""
                            )
                        }

                        Divider()

                        // Quality, issues, history and utilization
                        if let metrics = viewModel.metrics(for: network) {
                            NetworkInsightsSection(
                                insights: NetworkInsightBuilder.build(
                                    network: network,
                                    metrics: metrics,
                                    utilizationSamples: (viewModel.utilizationHistory[
                                        network.id] ?? []).compactMap { $0 },
                                    peers: viewModel.allNetworks))
                            QualityInspectorSection(
                                metrics: metrics,
                                recommendation: viewModel.analysis.bestChannel(for: network.band)
                            )
                            if let advice = viewModel.channelAdvice(for: network) {
                                ChannelAdviceSection(advice: advice)
                            }
                            HistoryInspectorSection(network: network, viewModel: viewModel)
                            UtilizationInspectorSection(network: network, viewModel: viewModel)
                            ProximityBeaconInspectorSection(network: network)
                            ClientsInspectorSection(network: network)
                            MLOInspectorSection(network: network, peers: viewModel.allNetworks)
                            RegulatoryInspectorSection(network: network)
                            VisibilityInspectorSection(network: network)
                            CoLocatedRadiosInspectorSection(
                                network: network,
                                siblings: viewModel.coLocatedSiblings(for: network),
                                onSelect: { sibling in
                                    viewModel.selectedNetworkId = sibling.id
                                }
                            )
                            OtherRadiosInspectorSection()
                        }

                        GroupBox("Label & Notes") {
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                                TextField(
                                    "Alias",
                                    text: Binding(
                                        get: { viewModel.annotation(for: network).alias },
                                        set: { value in
                                            var annotation = viewModel.annotation(for: network)
                                            annotation.alias = value
                                            viewModel.updateAnnotation(annotation, for: network)
                                        }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)

                                TextField(
                                    "Tags (comma separated)",
                                    text: Binding(
                                        get: { viewModel.annotation(for: network).tags.joined(separator: ", ") },
                                        set: { value in
                                            var annotation = viewModel.annotation(for: network)
                                            annotation.tags =
                                                value
                                                .split(separator: ",")
                                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                                .filter { !$0.isEmpty }
                                            viewModel.updateAnnotation(annotation, for: network)
                                        }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)

                                TextEditor(
                                    text: Binding(
                                        get: { viewModel.annotation(for: network).notes },
                                        set: { value in
                                            var annotation = viewModel.annotation(for: network)
                                            annotation.notes = value
                                            viewModel.updateAnnotation(annotation, for: network)
                                        }
                                    )
                                )
                                .font(.caption)
                                .frame(minHeight: 44, maxHeight: 70)
                                .scrollContentBackground(.hidden)
                                .background(DesignToken.Surface.subtleFill)
                                .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.badge))

                                HStack(spacing: DesignToken.Spacing.small) {
                                    Text("Row color").font(.caption)
                                    ColorPicker(
                                        "",
                                        selection: Binding(
                                            get: {
                                                Color(
                                                    nsColor: ColorHex.color(
                                                        from: viewModel.annotation(for: network).colorHex ?? ""
                                                    ) ?? .clear
                                                )
                                            },
                                            set: { value in
                                                viewModel.setNetworkColor(
                                                    ColorHex.hex(from: NSColor(value)), for: network
                                                )
                                            }
                                        ),
                                        supportsOpacity: false
                                    )
                                    .labelsHidden()
                                    .frame(width: 34)
                                    Button("Clear") {
                                        viewModel.setNetworkColor("", for: network)
                                    }
                                    .controlSize(.mini)
                                }

                                if viewModel.isSessionMode {
                                    HStack(spacing: DesignToken.Spacing.small) {
                                        Text(
                                            viewModel.hasUnsavedAnnotationEdits
                                                ? "Unsaved changes in this session snapshot"
                                                : "Saved in session snapshot"
                                        )
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        if viewModel.hasUnsavedAnnotationEdits {
                                            Button("Save to Session") {
                                                _ = viewModel.saveSessionAnnotations()
                                            }
                                            .controlSize(.mini)
                                        }
                                    }
                                } else {
                                    Text("Saved locally on this Mac")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, DesignToken.Spacing.tight)
                            .padding(.horizontal, DesignToken.Spacing.small)
                        }

                        // Specs
                        GroupBox("Technical Specs") {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading,
                                spacing: DesignToken.Spacing.medium
                            ) {
                                DetailRow(label: "Channel", value: InspectorValuePresentation.channel(network))
                                DetailRow(label: "Band", value: network.bandLabel)
                                DetailRow(
                                    label: "Width",
                                    value: InspectorValuePresentation.channelWidth(network))
                                DetailRow(
                                    label: "Generation",
                                    value: InspectorValuePresentation.generation(network))
                                if LegacyWiFiDetector.flag(network) {
                                    DetailRow(
                                        label: "Legacy 802.11b",
                                        value: "Only 1/2/5.5/11 Mbit/s basic rates")
                                }
                                DetailRow(
                                    label: "Max Rate",
                                    value: InspectorValuePresentation.maxRate(network))
                                DetailRow(label: "Vendor", value: network.vendor)
                                DetailRow(label: "Mode", value: network.mode)
                                if let noise = network.noise {
                                    DetailRow(label: "Noise", value: "\(noise) dBm")
                                }
                                if let snr = network.snr {
                                    DetailRow(label: "SNR", value: "\(snr) dB")
                                }
                                if let overhead = network.ssidOverheadPercent {
                                    DetailRow(
                                        label: "SSID overhead",
                                        value: String(format: "%.1f%% of airtime", overhead))
                                }

                                DetailRow(
                                    label: "Streams",
                                    value: InspectorValuePresentation.streams(network))
                            }
                            .padding(.vertical, DesignToken.Spacing.small)
                            .padding(.horizontal, DesignToken.Spacing.compact)
                        }

                        // Security
                        GroupBox("Security & Advanced") {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading,
                                spacing: DesignToken.Spacing.medium
                            ) {
                                DetailRow(label: "Protocol", value: network.security)
                                DetailRow(
                                    label: "Protection Mode",
                                    value: InspectorValuePresentation.protectionMode(network))
                                DetailRow(label: "WPS", value: InspectorValuePresentation.wps(network))
                                DetailRow(
                                    label: "Fast Transition (802.11r)",
                                    value: InspectorValuePresentation.fastTransition(network.fastTransition))
                                if let beacon = network.beaconInterval {
                                    DetailRow(label: "Beacon Interval", value: "\(beacon) ms")
                                }
                                DetailRow(
                                    label: "Country Code",
                                    value: InspectorValuePresentation.country(network.countryCode))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, DesignToken.Spacing.small)
                            .padding(.horizontal, DesignToken.Spacing.compact)
                        }

                        // Timestamps
                        GroupBox("Activity") {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading,
                                spacing: DesignToken.Spacing.medium
                            ) {
                                DetailRow(label: "First Seen", value: formatDate(network.firstSeen))
                                DetailRow(label: "Last Seen", value: formatDate(network.lastSeen))
                                DetailRow(label: "Seen Ago", value: "\(network.seen) sec")
                            }
                            .padding(.vertical, DesignToken.Spacing.small)
                            .padding(.horizontal, DesignToken.Spacing.compact)
                        }

                    }
                    .padding()
                } else {
                    // Empty State
                    VStack(spacing: DesignToken.Spacing.large) {
                        Spacer()
                        Image(systemName: "wifi.circle")
                            .font(Theme.Typography.emptyStateIcon)
                            .foregroundColor(Theme.Surface.emptyStateGlyph)
                        Text(
                            viewModel.selectedNetworkId == nil
                                ? "Select a network to view details"
                                : "The selected network is no longer visible. Select another network."
                        )
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .sheet(item: $radarTarget) { target in
            RadarView(target: target) { radarTarget = nil }
        }
    }

    private func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "-" }
        return TimeFormat.dateTime.string(from: date)
    }
}
