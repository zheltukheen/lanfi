import Foundation

/// One switch that answered for a MAC: the port it learned the address on, the
/// VLAN, and the LLDP neighbour on that port when the device is behind another
/// switch.
public struct SwitchPathStep: Equatable, Sendable {
    public let host: String?
    public let switchName: String?
    public let portLabel: String
    public let vlan: Int?
    public let vlanName: String?
    /// Set when that port leads to another device. A port with a neighbour but
    /// no management address ends the path without resolving it.
    public let nextHop: LLDPNeighbour?

    public init(
        host: String?, switchName: String? = nil, portLabel: String, vlan: Int? = nil,
        vlanName: String? = nil, nextHop: LLDPNeighbour? = nil
    ) {
        self.host = host
        self.switchName = switchName
        self.portLabel = portLabel
        self.vlan = vlan
        self.vlanName = vlanName
        self.nextHop = nextHop
    }

    /// The switch this step came from, as the operator named it.
    public var switchLabel: String {
        if let switchName, !switchName.isEmpty { return switchName }
        return host ?? "switch"
    }

    public var vlanLabel: String? {
        guard let vlan else { return nil }
        guard let vlanName, !vlanName.isEmpty else { return "VLAN \(vlan)" }
        return "VLAN \(vlan) · \(vlanName)"
    }

    /// True when the device is behind this port, so the path stops at a
    /// neighbour instead of an edge port.
    public var leadsOnward: Bool { nextHop != nil }
}

/// The switches that answered for one MAC, in the order they were read.
public struct SwitchPath: Equatable, Sendable {
    public let mac: String
    public let steps: [SwitchPathStep]

    public init(mac: String, steps: [SwitchPathStep] = []) {
        self.mac = mac
        self.steps = steps
    }

    /// The last switch placed the MAC on a port with nobody behind it.
    public var isResolved: Bool {
        guard let last = steps.last else { return false }
        return !last.leadsOnward
    }

    /// The furthest switch that answered, whether or not the port is an edge.
    public var lastStep: SwitchPathStep? { steps.last }

    /// The neighbour the path stopped at, when it stopped at an uplink.
    public var pendingHop: LLDPNeighbour? { steps.last?.nextHop }

    public func appending(_ step: SwitchPathStep) -> SwitchPath {
        SwitchPath(mac: mac, steps: steps + [step])
    }

    /// `core-sw · Gi1/0/24 → access-sw · Gi0/7 · VLAN 20`, which is what the
    /// inspector prints when a path is longer than one switch.
    public var text: String {
        steps.map { step in
            [step.switchLabel, step.portLabel, step.vlanLabel]
                .compactMap { $0 }
                .joined(separator: " · ")
        }.joined(separator: " → ")
    }
}

/// Turns the switch inventories that answered into one path for a MAC.
///
/// The first switch places the MAC on a port. If LLDP says a neighbour sits on
/// that port, the MAC is behind it, so the same question is asked of the
/// neighbour (when it advertised a management address) and the answers are
/// chained. Nothing is invented: a MAC that the next switch does not know ends
/// the path unresolved instead of reporting a guessed edge port.
public enum SwitchPathResolver {
    public static func step(
        mac: String, in inventory: SwitchInventory, host: String?
    ) -> SwitchPathStep? {
        guard let entry = inventory.bridge.port(forMAC: mac) else { return nil }
        let port = entry.interfaceIndex ?? entry.bridgePort
        return SwitchPathStep(
            host: host,
            switchName: inventory.neighbour(forLocalPort: port)?.systemName,
            portLabel: entry.portLabel,
            vlan: entry.vlan,
            vlanName: entry.vlan.flatMap(inventory.bridge.vlanName),
            nextHop: inventory.neighbour(forLocalPort: port))
    }

    /// The address the next read should go to: the neighbour's own management
    /// address, or nothing when it did not advertise one.
    public static func nextHost(for step: SwitchPathStep) -> String? {
        step.nextHop?.managementAddress
    }
}
