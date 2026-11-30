import Foundation
import LanFiCore

enum SwitchInventoryError: LocalizedError, Equatable {
    case noAnswer
    case noForwardingTable

    var errorDescription: String? {
        switch self {
        case .noAnswer:
            return "The switch did not answer SNMP. Check the address and the credentials."
        case .noForwardingTable:
            return
                "The switch answered but exposed no forwarding table. Bridge MIB access may be disabled, or the credentials may not be allowed to read it."
        }
    }
}

/// G15: reads a switch's BRIDGE-MIB/Q-BRIDGE forwarding table plus its LLDP
/// neighbours, so a MAC from the LAN scan can be placed on a port and a VLAN.
///
/// Read-only and bounded: every table is a GETNEXT walk capped at `maxRows`,
/// the community or the SNMPv3 credentials are used for this read only, and
/// nothing is written to the switch.
struct SwitchInventoryService: Sendable {
    var maxRows = 500
    var timeout: TimeInterval = 2

    func read(host: String, community: String) async throws -> SwitchInventory {
        try await read { root in
            try await SNMPClient.walk(
                host: host, community: community, root: root, maxRows: maxRows, timeout: timeout)
        }
    }

    /// The same tables over SNMPv3/USM: authenticated, and encrypted when the
    /// security level asks for it.
    func read(host: String, credentials: SNMPv3Credentials) async throws -> SwitchInventory {
        try await read { root in
            try await SNMPClient.walk(
                host: host, credentials: credentials, root: root, maxRows: maxRows,
                timeout: timeout)
        }
    }

    /// One table walk per root, shared by both SNMP versions so the two paths
    /// cannot drift apart.
    private func read(
        walk: @escaping @Sendable (String) async throws -> [(oid: String, value: SNMPValue)]
    ) async throws -> SwitchInventory {
        // Every table is an independent GETNEXT walk and each call opens its own
        // socket, so they run together: a switch that answers slowly used to pay
        // one timeout per table, twelve times over, before the sheet showed
        // anything. Order is restored below because the decoder does not care.
        let roots = BridgeMIB.walkRoots + LLDP.walkRoots
        let walked = await withTaskGroup(
            of: (index: Int, rows: [(oid: String, value: SNMPValue)]).self
        ) { group in
            for (index, root) in roots.enumerated() {
                group.addTask {
                    (index, (try? await walk(root)) ?? [])
                }
            }
            var collected: [(index: Int, rows: [(oid: String, value: SNMPValue)])] = []
            for await result in group { collected.append(result) }
            return collected.sorted { $0.index < $1.index }
        }

        var varBinds: [SNMPVarBind] = []
        var answeredTables = 0

        for result in walked where !result.rows.isEmpty {
            answeredTables += 1
            varBinds.append(
                contentsOf: result.rows.map {
                    SNMPVarBind(oid: $0.oid, value: Self.rawValue($0.value))
                })
        }

        guard answeredTables > 0 else { throw SwitchInventoryError.noAnswer }
        let bridge = BridgeMIB.decode(varBinds)
        guard bridge.hasForwardingTable else { throw SwitchInventoryError.noForwardingTable }
        return SwitchInventory(bridge: bridge, neighbours: LLDP.decode(varBinds))
    }

    nonisolated static func rawValue(_ value: SNMPValue) -> SNMPRawValue {
        switch value {
        case .integer(let value): return .integer(value)
        case .counter(let value): return .counter(value)
        case .string(let value): return .text(value)
        case .bytes(let value): return .octets(value)
        case .null, .endOfMibView: return .null
        }
    }
}
