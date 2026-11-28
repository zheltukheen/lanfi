import Foundation

/// G13: a deliberately small capacity estimate — PHY rate for the AP's band,
/// width, generation and stream count, times an airtime efficiency, divided by
/// the throughput each client is expected to need. It ranks APs honestly and
/// says “estimate” everywhere; it is not an airtime simulation.
enum CapacityEstimator {
    /// Share of the PHY rate a real network gets after beacons, contention,
    /// management traffic and retries.
    static let defaultEfficiency = 0.55
    static let defaultTargetMbps = 25.0

    struct Estimate: Equatable {
        let phyMbps: Int
        let usableMbps: Double
        let clients: Int
        let streams: Int
    }

    static func streams(for network: NetworkModel) -> Int {
        min(max(network.streams ?? 2, 1), 4)
    }

    /// Per-stream PHY rate in Mbit/s for one spatial stream, from the standard's
    /// best MCS at a long guard interval — close enough to rank APs.
    static func singleStreamRate(generation: WiFiStandard, widthMHz: Int) -> Int? {
        let width = widthMHz > 0 ? widthMHz : 20
        switch generation {
        case .mode11b: return 11
        case .mode11g, .mode11a: return 54
        case .mode11n:
            switch width {
            case 40...: return 150
            default: return 72
            }
        case .mode11ac:
            switch width {
            case 160...: return 867
            case 80...: return 433
            case 40...: return 200
            default: return 87
            }
        case .mode11ax:
            switch width {
            case 160...: return 1201
            case 80...: return 600
            case 40...: return 287
            default: return 143
            }
        case .mode11be:
            switch width {
            case 320...: return 2882
            case 160...: return 1441
            case 80...: return 720
            case 40...: return 344
            default: return 172
            }
        case .unknown: return nil
        }
    }

    static func estimate(
        for network: NetworkModel, targetMbps: Double = defaultTargetMbps,
        efficiency: Double = defaultEfficiency
    ) -> Estimate? {
        guard targetMbps > 0,
            let perStream = singleStreamRate(
                generation: network.generation, widthMHz: network.channelWidthMHz)
        else { return nil }
        let streams = streams(for: network)
        let phy = perStream * streams
        let usable = Double(phy) * min(max(efficiency, 0.1), 1)
        return Estimate(
            phyMbps: phy, usableMbps: usable,
            clients: Int((usable / targetMbps).rounded(.down)), streams: streams)
    }
}
