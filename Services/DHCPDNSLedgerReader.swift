import Foundation
import SystemConfiguration
import SystemConfiguration.SCDynamicStoreCopyDHCPInfo

/// Reads DHCPv4 lease details and the DNS configuration SystemConfiguration
/// stores for each service. The reader only reports stored values; it does not
/// inspect DNS traffic or prove which resolver answers a query.
enum DHCPDNSLedgerReader {
    static func read() -> DHCPDNSLedger {
        let generatedAt = Date()
        guard
            let store = SCDynamicStoreCreate(
                nil, "LanFi.DHCPDNSLedger" as CFString, nil, nil)
        else { return .empty }

        func value(_ key: String) -> [String: Any]? {
            SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any]
        }

        let globalIPv4 = value("State:/Network/Global/IPv4")
        let primaryServiceID = globalIPv4?["PrimaryService"] as? String
        let globalDNS = value("State:/Network/Global/DNS")
        let defaultDNSServers = globalDNS?["ServerAddresses"] as? [String] ?? []
        let defaultSearchDomains = globalDNS?["SearchDomains"] as? [String] ?? []

        var names: [String: (name: String?, interface: String?)] = [:]
        if let prefs = SCPreferencesCreate(
            nil, "LanFi.DHCPDNSLedger" as CFString, nil),
            let services = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService]
        {
            for service in services {
                guard let id = SCNetworkServiceGetServiceID(service) as String? else { continue }
                let interface = SCNetworkServiceGetInterface(service).flatMap {
                    SCNetworkInterfaceGetBSDName($0) as String?
                }
                names[id] = (SCNetworkServiceGetName(service) as String?, interface)
            }
        }

        let keys =
            SCDynamicStoreCopyKeyList(
                store, "State:/Network/Service/.*/DHCP" as CFString) as? [String] ?? []

        var leases: [DHCPLeaseSnapshot] = []
        for key in keys {
            let parts = key.components(separatedBy: "/")
            guard parts.count >= 5, parts[3] != "*" else { continue }
            let serviceID = parts[3]
            guard let info = SCDynamicStoreCopyDHCPInfo(store, serviceID as CFString) else {
                continue
            }

            func optionData(_ code: UInt8) -> Data? {
                guard let raw = DHCPInfoGetOptionData(info, code) else { return nil }
                return raw as Data
            }

            let stateDNS = value("State:/Network/Service/\(serviceID)/DNS") ?? [:]
            let setupDNS = value("Setup:/Network/Service/\(serviceID)/DNS") ?? [:]
            let serviceInfo = names[serviceID]

            let lease = DHCPLeaseSnapshot(
                serviceID: serviceID,
                serviceName: serviceInfo?.name,
                interfaceName: serviceInfo?.interface,
                isPrimaryIPv4: serviceID == primaryServiceID,
                leaseStart: date(DHCPInfoGetLeaseStartTime(info)),
                leaseExpiry: date(DHCPInfoGetLeaseExpirationTime(info)),
                leaseSeconds: optionData(51).flatMap(DHCPOptionDecoder.seconds),
                serverID: optionData(54).flatMap(DHCPOptionDecoder.ipv4),
                offeredDNSServers: optionData(6).flatMap(DHCPOptionDecoder.ipv4List) ?? [],
                offeredDomainName: optionData(15).flatMap(DHCPOptionDecoder.string),
                offeredSearchDomains: optionData(119).map(DHCPOptionDecoder.searchDomains) ?? [],
                stateDNSServers: stateDNS["ServerAddresses"] as? [String] ?? [],
                manualDNSServers: setupDNS["ServerAddresses"] as? [String] ?? [],
                stateSearchDomains: stateDNS["SearchDomains"] as? [String] ?? [],
                supplementalMatchDomains: stateDNS["SupplementalMatchDomains"] as? [String] ?? [],
                supplementalDNSServers: stateDNS["SupplementalDNSServers"] as? [String] ?? []
            )
            leases.append(lease)
        }

        leases.sort { lhs, rhs in
            if lhs.isPrimaryIPv4 != rhs.isPrimaryIPv4 { return lhs.isPrimaryIPv4 }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }

        return DHCPDNSLedger(
            generatedAt: generatedAt,
            primaryServiceID: primaryServiceID,
            defaultDNSServers: defaultDNSServers,
            defaultSearchDomains: defaultSearchDomains,
            leases: leases
        )
    }

    private static func date(_ value: CFDate?) -> Date? {
        guard let value else { return nil }
        return value as Date
    }
}
