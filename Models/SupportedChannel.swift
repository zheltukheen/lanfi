import Foundation

struct SupportedChannel: Identifiable, Hashable {
    let band: WiFiBand
    let channel: Int

    var id: String { "\(band.rawValue)-\(channel)" }
}

extension SupportedChannel {
    static func groups(in networks: [NetworkModel]) -> [SupportedChannel: [NetworkModel]] {
        Dictionary(grouping: networks.filter { $0.channel > 0 }) {
            SupportedChannel(band: $0.band, channel: $0.channel)
        }
    }
}
