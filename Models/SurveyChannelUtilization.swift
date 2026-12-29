import Foundation

/// One radio the scan heard while a point was taken, reduced to the two fields
/// that decide airtime sharing: its channel and its level here.
struct SurveyChannelNeighbor: Equatable, Sendable {
    let channel: Int
    let rssi: Int
}

/// How busy a channel is at one point, estimated from the scan's neighbours.
/// macOS does not expose the radio's airtime counters, so this is a model, not
/// a measurement: every neighbour audible on the channel adds a share of
/// airtime that grows with its level. The value is stored per point, so a
/// channel report can separate a clean channel from a crowded one.
enum SurveyChannelUtilization {
    /// Below this level a neighbour barely takes airtime, so it does not count.
    static let thresholdDbm = SurveyHeatLayer.coChannelThresholdDbm
    /// A neighbour at or above `fullShareDbm` adds this much load. Four such
    /// radios fill the channel.
    static let sharePerRadio = 25.0
    /// The level at which one neighbour takes its whole share.
    static let fullShareDbm = -70

    static func neighbors(for network: NetworkModel, in networks: [NetworkModel]) -> [SurveyChannelNeighbor] {
        networks.filter { $0.band == network.band && $0.bssid != network.bssid }
            .map { SurveyChannelNeighbor(channel: $0.channel, rssi: $0.signal) }
    }

    /// Load in percent, clamped to 100. Nil when the serving channel is unknown
    /// (channel 0), because then no neighbour can be matched to it. A channel
    /// with no neighbour records 0, not nil: the scan did look.
    static func percent(channel: Int, neighbors: [SurveyChannelNeighbor]) -> Int? {
        guard channel > 0 else { return nil }
        let total =
            neighbors
            .filter { $0.channel == channel && $0.rssi >= thresholdDbm }
            .reduce(0.0) { $0 + share(for: $1.rssi) }
        return min(100, Int(total.rounded()))
    }

    /// One neighbour's share. A weak radio still takes some air, so the share
    /// falls linearly to zero at the threshold instead of jumping from full.
    static func share(for rssi: Int) -> Double {
        guard rssi >= thresholdDbm else { return 0 }
        let capped = Double(min(rssi, fullShareDbm))
        let span = Double(fullShareDbm - thresholdDbm)
        return sharePerRadio * (capped - Double(thresholdDbm)) / span
    }
}
