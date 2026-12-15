import Foundation
import LanFiCore

/// One neighbour a beacon advertises in its Reduced Neighbor Report (element
/// 201), joined with what the scan can see of that neighbour.
///
/// An RNR entry is an advertisement, not a measurement: it says "my other radio
/// sits on this channel", never "you will hear it from here". The short SSID in
/// an entry is a hash of the SSID, so it can never be shown as a network name.
struct RNRMapEntry: Identifiable, Equatable {
    let reportingSSID: String
    let reportingBSSID: String
    let neighbor: RNRNeighbor
    /// BSSID of the neighbour when the current scan sees it, else nil.
    let visibleBSSID: String?
    let visibleSignal: Int?

    var id: String { "\(reportingBSSID)-\(neighbor.id)" }
    var isSixGHz: Bool { neighbor.isSixGHz }
    var isVisible: Bool { visibleBSSID != nil }
}

enum RNRMap {

    /// Every advertised neighbour of every network in the scan, one row per
    /// reporter and neighbour. Duplicate entries from one reporter collapse.
    static func entries(in networks: [NetworkModel]) -> [RNRMapEntry] {
        let scanned = Dictionary(
            networks.map { ($0.bssid.uppercased(), $0) }, uniquingKeysWith: { first, _ in first })

        var entries: [RNRMapEntry] = []
        var seen: Set<String> = []

        for network in networks {
            for element in network.informationElements where element.elementId == 201 {
                guard let data = Data(elementHex: element.rawHex) else { continue }
                for neighbor in ReducedNeighborReport.parse(data) {
                    let entry = RNRMapEntry(
                        reportingSSID: network.displaySSID,
                        reportingBSSID: network.bssid.uppercased(),
                        neighbor: neighbor,
                        visibleBSSID: neighbor.bssid.flatMap { scanned[$0.uppercased()]?.bssid },
                        visibleSignal: neighbor.bssid.flatMap { scanned[$0.uppercased()]?.signal })
                    guard seen.insert(entry.id).inserted else { continue }
                    entries.append(entry)
                }
            }
        }

        return entries.sorted { left, right in
            if left.neighbor.channel != right.neighbor.channel {
                return left.neighbor.channel < right.neighbor.channel
            }
            if left.reportingSSID != right.reportingSSID {
                return left.reportingSSID.localizedCaseInsensitiveCompare(right.reportingSSID)
                    == .orderedAscending
            }
            return left.id < right.id
        }
    }

    /// The neighbours on 6 GHz, which is where RNR earns its place: a 2.4 or
    /// 5 GHz beacon is the only way a client learns the 6 GHz channel.
    static func sixGHzEntries(in networks: [NetworkModel]) -> [RNRMapEntry] {
        entries(in: networks).filter(\.isSixGHz)
    }
}
