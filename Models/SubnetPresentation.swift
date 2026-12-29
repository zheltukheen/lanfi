import Foundation
import LanFiCore

/// Presentation for the Subnet Calculator. CIDR is the primary result; the
/// class label stays a historical extra for the first octet, and /31 and /32
/// use their special point-to-point and single-host wording.
struct SubnetPresentation: Equatable {
    let input: String
    let result: SubnetInfo?
    let errorMessage: String?

    var cidrText: String { result?.cidr ?? "—" }
    var usableRangeText: String {
        guard let result else { return "—" }
        let first = result.firstUsable?.description ?? "—"
        let last = result.lastUsable?.description ?? "—"
        return first == last ? first : "\(first) – \(last)"
    }

    var prefixText: String { result.map { "/\($0.prefixLength)" } ?? "—" }
    var totalAddressesText: String { result.map { "\($0.totalAddresses)" } ?? "—" }
    var usableHostsText: String { result.map { "\($0.usableHosts)" } ?? "—" }
    var networkText: String { result?.network.description ?? "—" }
    var broadcastText: String { result?.broadcast.description ?? "—" }
    var netmaskText: String { result?.netmask.description ?? "—" }
    var wildcardText: String { result?.wildcard.description ?? "—" }

    /// A historical class label from the first octet. It is not a routing result.
    var networkClassText: String {
        guard let result else { return "—" }
        let first = (result.network.value >> 24) & 0xff
        switch first {
        case 1...126: return "A"
        case 128...191: return "B"
        case 192...223: return "C"
        case 224...239: return String(localized: "D (multicast)")
        case 240...255: return String(localized: "E (reserved)")
        default: return "—"
        }
    }

    var classNote: String {
        String(
            localized:
                "Network class is a historical label from the first octet; CIDR is the routing prefix."
        )
    }

    var rangeNote: String {
        guard let result else { return "" }
        switch result.prefixLength {
        case 31:
            return String(
                localized:
                    "Point-to-point link (/31): both addresses are usable and there is no broadcast."
            )
        case 32:
            return String(
                localized: "Single host (/32): one address, no network or broadcast.")
        default:
            return String(
                localized:
                    "Network and broadcast addresses are excluded from usable hosts.")
        }
    }

    var hasResult: Bool { result != nil }

    static func copyText(for subnet: SubnetInfo) -> String {
        """
        LanFi subnet \(subnet.cidr)
        Network: \(subnet.network)
        Broadcast: \(subnet.broadcast)
        Netmask: \(subnet.netmask)
        Wildcard: \(subnet.wildcard)
        Prefix length: /\(subnet.prefixLength)
        Total addresses: \(subnet.totalAddresses)
        Usable: \(SubnetPresentation(input: "", result: subnet, errorMessage: nil).usableRangeText)
        Hosts: \(subnet.usableHosts)
        """
    }
}
