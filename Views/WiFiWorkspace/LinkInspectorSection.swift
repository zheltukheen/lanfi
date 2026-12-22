import SwiftUI

/// Connected-link telemetry block (P2.6). Values are sampled every 5 s; NSS is
/// derived from the beacon's spatial streams and labelled as a capability
/// because CoreWLAN does not expose MCS/NSS for the live link.
struct LinkInspectorSection: View {
    let network: NetworkModel

    @StateObject private var monitor = ConnectedLinkMonitor()

    private var summary: LinkTelemetrySummary { monitor.summary }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading,
                    spacing: DesignToken.Spacing.small
                ) {
                    DetailRow(
                        label: "Rate",
                        value: LinkTelemetryPresentation.rate(monitor.rateMbps ?? summary.latest?.rateMbps))
                    DetailRow(label: "PHY", value: network.generationLabel)
                    DetailRow(
                        label: "Width",
                        value: LinkTelemetryPresentation.width(monitor.widthMHz))
                    DetailRow(
                        label: "Band / channel",
                        value: "\(network.bandLabel) · \(monitor.channel ?? network.channel)")
                    DetailRow(
                        label: "Streams",
                        value: LinkTelemetryPresentation.nssCapability(streams: network.streams))
                    DetailRow(
                        label: "Noise",
                        value: (monitor.noise ?? network.noise).map { "\($0) dBm" } ?? "—")
                    DetailRow(label: "Cipher", value: network.security)
                    DetailRow(label: "BSSID", value: network.bssid.isEmpty ? "—" : network.bssid)
                }

                if summary.sampleCount > 1, let minimum = summary.rateMin, let maximum = summary.rateMax,
                    let average = summary.rateAverage
                {
                    Text(
                        String(
                            format: String(localized: "%lld samples · %.0f–%.0f Mbps · average %.0f"),
                            summary.sampleCount, minimum, maximum, average)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                } else if summary.sampleCount == 1 {
                    Text("Collecting link samples every 5 s…")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Text("NSS is the beacon's capability, not a live measurement.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(DesignToken.Spacing.tight)
        } label: {
            Label("Link", systemImage: "antenna.radiowaves.left.and.right")
        }
        .onAppear { monitor.start(bssid: network.bssid) }
        .onDisappear { monitor.stop() }
    }
}
