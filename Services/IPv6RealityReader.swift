import Foundation
import SystemConfiguration
import LanFiCore

/// Reads IPv6 interface flags and router information from SystemConfiguration
/// and the IPv6 default routes from the kernel table. The two sources can
/// disagree; the report keeps that disagreement instead of picking a winner.
enum IPv6RealityReader {
    static func read() async -> IPv6RealityReport {
        await Task.detached(priority: .utility) {
            let dynamic = readDynamicStore()
            let routes = readDefaultRoutes()
            return IPv6RealityCheck.report(
                interfaces: dynamic.interfaces,
                defaultRoutes: routes.routes,
                dnsServers: dynamic.dnsServers,
                routeTableReadable: routes.readable,
                interfacesReadable: dynamic.readable
            )
        }.value
    }

    private static func readDynamicStore() -> (
        interfaces: [IPv6InterfaceSnapshot], dnsServers: [String], readable: Bool
    ) {
        guard
            let store = SCDynamicStoreCreate(
                nil, "LanFi.IPv6Reality" as CFString, nil, nil)
        else { return ([], [], false) }

        func value(_ key: String) -> [String: Any]? {
            SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any]
        }

        let dnsServers =
            value("State:/Network/Global/DNS")?["ServerAddresses"] as? [String] ?? []
        guard
            let keys = SCDynamicStoreCopyKeyList(
                store, "State:/Network/Interface/.*/IPv6" as CFString) as? [String]
        else { return ([], dnsServers, false) }

        var snapshots: [IPv6InterfaceSnapshot] = []
        for key in keys {
            let parts = key.components(separatedBy: "/")
            guard parts.count >= 5, parts[3] != "*" else { continue }
            let interface = parts[3]
            guard let raw = value(key) else { continue }
            let addresses = raw["Addresses"] as? [String] ?? []
            let flags = (raw["Flags"] as? [NSNumber])?.map(\.uint32Value) ?? []
            let prefixes = (raw["PrefixLength"] as? [NSNumber])?.map(\.intValue) ?? []

            var states: [IPv6AddressState] = []
            for (index, address) in addresses.enumerated() {
                let flag = index < flags.count ? flags[index] : 0
                let prefix = index < prefixes.count ? prefixes[index] : nil
                states.append(
                    IPv6AddressState(address: address, prefixLength: prefix, flags: flag))
            }
            snapshots.append(
                IPv6InterfaceSnapshot(
                    interface: interface,
                    addresses: states,
                    publishedRouter: raw["Router"] as? String
                ))
        }
        return (snapshots, dnsServers, true)
    }

    private static func readDefaultRoutes() -> (
        routes: [IPv6DefaultRoute], readable: Bool
    ) {
        let executable = "/usr/sbin/netstat"
        guard FileManager.default.isExecutableFile(atPath: executable),
            let result = try? ChildProcessIO.run(executable, ["-rn", "-f", "inet6"]),
            result.status == 0
        else { return ([], false) }
        let routes = RouteTableParser.parse(result.text)
            .filter(\.isDefault)
            .map { IPv6DefaultRoute(gateway: $0.gateway, interface: $0.interface) }
        return (routes, true)
    }
}
