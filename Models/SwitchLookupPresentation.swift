import Foundation
import LanFiCore

/// Details for a MAC that the forwarding table really contains. Optional
/// fields stay nil when the switch did not report them.
struct SwitchLookupDetails: Equatable {
    let entry: SwitchPortEntry
    let vlanName: String?
    let uplink: String?
    let neighbourDetail: String?
    let path: SwitchPath?
    let notes: [String]

    var locationLine: String {
        var parts = [entry.portLabel]
        if let vlan = entry.vlan {
            if let vlanName, !vlanName.isEmpty {
                parts.append("VLAN \(vlan) · \(vlanName)")
            } else {
                parts.append("VLAN \(vlan)")
            }
        }
        return parts.joined(separator: " · ")
    }

    /// The device sits behind an uplink, so the edge port is on another switch.
    var isPartial: Bool {
        guard let path else { return false }
        return path.pendingHop != nil
    }

    var pendingHop: LLDPNeighbour? { path?.pendingHop }

    var headline: String {
        if isPartial {
            return String(
                format: String(localized: "Seen on %@ behind an uplink"), locationLine)
        }
        return String(format: String(localized: "Learned on %@"), locationLine)
    }
}

/// The answer of a switch read. `found` is only returned for a real row in
/// the forwarding table, never for an inventory that answered without one.
enum SwitchLookupOutcome: Equatable {
    case idle
    case reading
    case unavailable(String)
    case emptyForwardingTable
    case noDevice
    case noMAC
    case notFound(host: String?)
    case found(SwitchLookupDetails)
}

/// Pure presentation for Switch Port Lookup. An error or a read in flight
/// hides the previous answer, so a failed read cannot look like a found port.
struct SwitchLookupPresentation: Equatable {
    let device: LANDevice?
    let host: String?
    let inventory: SwitchInventory?
    let path: SwitchPath?
    let errorMessage: String?
    let isReading: Bool
    let onlyThisDevice: Bool

    var outcome: SwitchLookupOutcome {
        if let errorMessage { return .unavailable(errorMessage) }
        if isReading { return .reading }
        guard let inventory else { return .idle }
        guard inventory.bridge.hasForwardingTable else {
            return .unavailable(
                String(
                    localized:
                        "The switch answered but exposed no forwarding table. Bridge MIB access may be disabled, or the credentials may not be allowed to read it."
                ))
        }
        guard inventory.bridge.ports.isEmpty == false else { return .emptyForwardingTable }
        guard let device else { return .noDevice }
        guard let mac = device.mac, !mac.isEmpty else { return .noMAC }
        guard let entry = inventory.bridge.port(forMAC: mac) else {
            return .notFound(host: host)
        }
        let neighbour = inventory.neighbour(
            forLocalPort: entry.interfaceIndex ?? entry.bridgePort)
        var notes: [String] = []
        if entry.vlan == nil {
            notes.append(
                String(localized: "The switch did not report a VLAN for this port."))
        }
        if entry.portName?.isEmpty ?? true {
            notes.append(
                String(
                    localized:
                        "The switch did not report a port name; the port number is shown."
                ))
        }
        if let hop = path?.pendingHop {
            if hop.managementAddress == nil {
                notes.append(
                    String(
                        localized:
                            "This switch did not advertise a management address for its uplink. Enter the next switch's address and read again."
                    ))
            } else {
                notes.append(
                    String(
                        localized:
                            "The device sits behind an uplink. Read the next switch to find its edge port."
                    ))
            }
        }
        return .found(
            SwitchLookupDetails(
                entry: entry, vlanName: entry.vlan.flatMap(inventory.bridge.vlanName),
                uplink: inventory.uplinkDescription(for: entry),
                neighbourDetail: neighbour?.detail, path: path, notes: notes))
    }

    var entries: [SwitchPortEntry] {
        guard let inventory else { return [] }
        guard onlyThisDevice, let mac = device?.mac,
            let key = BridgeMIB.normalizedMAC(mac)
        else { return inventory.bridge.ports }
        return inventory.bridge.ports.filter { $0.mac == key }
    }

    var forwardingSummary: String? {
        guard let inventory else { return nil }
        return String(
            format: String(localized: "%lld ports · %lld VLANs"),
            inventory.bridge.ports.count, inventory.bridge.vlanNames.count)
    }
}
