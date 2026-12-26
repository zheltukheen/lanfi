import Foundation

/// Pure selection rules for the Overview Wi-Fi landscape. The dashboard reads
/// the full measurement set and keeps its band/channel drill-down local, so a
/// table filter in the analyzer cannot hide networks here and the counts can
/// always show filtered versus total.
struct OverviewWiFiDrilldown {
    let networks: [NetworkModel]
    let selectedBand: WiFiBand?
    let selectedChannel: SupportedChannel?

    var countsByBand: [WiFiBand: Int] {
        Dictionary(grouping: networks, by: \.band).mapValues(\.count)
    }

    var availableBands: [WiFiBand] {
        let counts = countsByBand
        return WiFiBand.allCases.filter { counts[$0] != nil }
    }

    /// A band survives only while the full set still has a network in it.
    var effectiveBand: WiFiBand? {
        guard let selectedBand, countsByBand[selectedBand] != nil else { return nil }
        return selectedBand
    }

    var visibleNetworks: [NetworkModel] {
        let band = effectiveBand
        return networks.filter { band == nil || $0.band == band }
    }

    var groups: [SupportedChannel: [NetworkModel]] {
        SupportedChannel.groups(in: visibleNetworks)
    }

    /// A channel survives only while it exists in the band-filtered set.
    var effectiveChannel: SupportedChannel? {
        guard let selectedChannel, groups[selectedChannel] != nil else { return nil }
        return selectedChannel
    }

    var rows: [NetworkModel] {
        let scoped = effectiveChannel.flatMap { groups[$0] } ?? visibleNetworks
        return scoped.sorted {
            $0.signal == $1.signal ? $0.id < $1.id : $0.signal > $1.signal
        }
    }

    var hasFilter: Bool {
        effectiveBand != nil || effectiveChannel != nil
    }
}

/// Labels for the Overview connection card. A link rate is what the radio
/// reports; it is not a measured throughput.
enum OverviewLinkRate {
    static func text(maxRate: Double?) -> String {
        guard let rate = maxRate, rate > 0 else { return "—" }
        return String(format: "%.0f Mbit/s", rate)
    }
}
