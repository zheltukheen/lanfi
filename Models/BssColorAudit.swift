import Foundation
import LanFiCore

/// One thing the scan can say about BSS color, with the limit of that claim.
struct BssColorFinding: Identifiable, Equatable {
    enum Kind: String, Equatable {
        /// Two or more BSSIDs announce one colour on one channel.
        case sameColor
        /// The AP publishes BSS Color Disabled, so its colour is not used.
        case coloringDisabled
    }

    let kind: Kind
    let color: Int
    let channel: Int
    let ssid: String
    let bssids: [String]
    let detail: String

    var id: String { "\(kind.rawValue)-\(color)-\(channel)-\(bssids.joined(separator: ","))" }
}

/// Reads BSS colours from the HE Operation element and reports only what a
/// single scan position can support.
///
/// A repeated colour is a naming collision, not interference: two BSSs that use
/// the same colour on the same channel may fail to tell each other apart, but
/// only the APs can confirm a collision. Colours on different channels never
/// interact, and one radio with several SSIDs shares one colour by design, so a
/// repeated colour is listed as a suspect pair, not as a fault.
enum BssColorAudit {

    static func info(for network: NetworkModel) -> HEOperationInfo? {
        for element in network.informationElements
        where element.elementId == 255 && element.name.contains("HE Operation") {
            if let info = HEOperationInfo.parse(elementRawHex: element.rawHex) {
                return info
            }
        }
        return nil
    }

    static func findings(in networks: [NetworkModel]) -> [BssColorFinding] {
        var findings: [BssColorFinding] = []

        // Same colour, same channel, different BSSIDs. A different band cannot
        // hear the other BSS, so the band is part of the key.
        var groups: [String: [NetworkModel]] = [:]
        for network in networks {
            guard let color = info(for: network)?.usableColor else { continue }
            let key = "\(network.band.rawValue)-\(network.channel)-\(color)"
            groups[key, default: []].append(network)
        }

        for group in groups.values {
            let bssids = Array(Set(group.map(\.bssid).filter { !$0.isEmpty })).sorted()
            guard bssids.count > 1, let first = group.first,
                let color = info(for: first)?.usableColor
            else { continue }
            findings.append(
                BssColorFinding(
                    kind: .sameColor,
                    color: color,
                    channel: first.channel,
                    ssid: first.displaySSID,
                    bssids: bssids,
                    detail: String(
                        format: String(
                            localized:
                                "Color %lld on channel %lld is announced by %lld BSSIDs: %@. Two BSSs with one color on one channel may collide, but only the APs can confirm it. This is not an interference measurement."
                        ), color, first.channel, bssids.count, bssids.joined(separator: ", "))
                ))
        }

        for network in networks {
            guard let info = info(for: network), info.bssColorDisabled else { continue }
            findings.append(
                BssColorFinding(
                    kind: .coloringDisabled,
                    color: info.bssColor,
                    channel: network.channel,
                    ssid: network.displaySSID,
                    bssids: [network.bssid],
                    detail: String(
                        format: String(
                            localized:
                                "Coloring is off for %@ on channel %lld: the AP announces BSS Color Disabled, so its frames carry no usable color."
                        ), network.displaySSID, network.channel)
                ))
        }

        return findings.sorted { left, right in
            if left.kind != right.kind { return left.kind == .sameColor }
            if left.channel != right.channel { return left.channel < right.channel }
            return left.ssid.localizedCaseInsensitiveCompare(right.ssid) == .orderedAscending
        }
    }
}
