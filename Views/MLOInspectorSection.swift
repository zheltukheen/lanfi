import SwiftUI

/// Wi-Fi 7 multi-link detail. A live scan carries the Multi-Link element but
/// Apple's scan APIs do not report every link's BSSID, so each link says what
/// it knows: the BSSID when the element had one, and the band, channel, signal
/// and generation when that BSSID is also visible in the current scan.
struct MLOInspectorSection: View {
    let network: NetworkModel
    var peers: [NetworkModel] = []

    private var info: MLOInfo? {
        MLOInfo.parse(elements: network.informationElements, widthMHz: network.channelWidthMHz)
    }

    private func peer(for bssid: String) -> NetworkModel? {
        peers.first { $0.bssid.caseInsensitiveCompare(bssid) == .orderedSame }
    }

    var body: some View {
        GroupBox {
            if let info {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                    if let apMLD = info.apMLD {
                        fact("AP MLD", apMLD)
                    }
                    if !info.links.isEmpty {
                        Text(
                            String(
                                format: String(localized: "Links advertised: %lld"),
                                info.links.count)
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                    ForEach(info.links) { link in
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            HStack {
                                Text(
                                    String(
                                        format: String(localized: "Link %lld"),
                                        link.linkID)
                                )
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                Spacer()
                                Text(link.bssid ?? String(localized: "BSSID not advertised"))
                                    .font(.caption2.monospaced())
                                    .lineLimit(1)
                            }
                            if let bssid = link.bssid {
                                if let peer = peer(for: bssid) {
                                    Text(
                                        "\(peer.band.label) · ch \(peer.channel) · \(peer.signal) dBm · \(peer.generationLabel)"
                                    )
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                } else {
                                    Text("Not visible in this scan")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if info.links.isEmpty {
                        Text("Link IDs present, no per-link BSSID in the captured IE.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    fact("320 MHz", info.is320MHz ? "Yes" : "No")
                }
                .padding(DesignToken.Spacing.tight)
            } else {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    Text("No Multi-Link element for this BSSID. Capture a Wi-Fi 7 beacon to see link sets.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if network.generation == .mode11be {
                        Text(
                            "This BSSID advertises EHT. macOS scan results omit per-link BSSIDs; monitor-mode beacons in Offline packet analysis assemble the full link set."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(DesignToken.Spacing.tight)
            }
        } label: {
            Label("Wi-Fi 7 / MLO", systemImage: "point.3.connected.trianglepath.dotted")
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption2).foregroundColor(.secondary)
            Spacer()
            Text(value).font(.caption2.monospaced()).lineLimit(1)
        }
    }
}
