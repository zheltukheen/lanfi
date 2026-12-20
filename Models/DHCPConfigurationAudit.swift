import Foundation

struct DHCPConfigurationSnapshot: Equatable, Sendable {
    let interface: String
    let assignedIPv4: String?
    let subnetMask: String?
    let routers: [String]
    let dnsServers: [String]
    let serverIdentifier: String?
    let leaseSeconds: UInt32?
    let domainName: String?
    let domainSearch: [String]
    let hasClasslessStaticRoutes: Bool

    var isInfiniteLease: Bool { leaseSeconds == UInt32.max }
}

struct DHCPSystemResolver: Equatable, Sendable {
    let section: String
    let number: Int
    let domain: String?
    let searchDomains: [String]
    let nameservers: [String]
    let interfaceName: String?
    let flags: [String]
}

enum SCUtilDNSParser {
    static func parse(_ text: String) -> [DHCPSystemResolver] {
        var resolvers: [DHCPSystemResolver] = []
        var section = "default"
        var number: Int? = nil
        var domain: String? = nil
        var search: [String] = []
        var nameservers: [String] = []
        var interfaceName: String? = nil
        var flags: [String] = []

        func reset() {
            number = nil
            domain = nil
            search = []
            nameservers = []
            interfaceName = nil
            flags = []
        }

        func finish() {
            if let number {
                resolvers.append(
                    DHCPSystemResolver(
                        section: section, number: number, domain: domain, searchDomains: search,
                        nameservers: nameservers, interfaceName: interfaceName, flags: flags))
            }
            reset()
        }

        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("resolver #") {
                finish()
                number = Int(trimmed.dropFirst("resolver #".count))
                continue
            }
            if trimmed.hasPrefix("DNS configuration") {
                finish()
                section = trimmed
                continue
            }
            guard number != nil, let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: colon)...])
                .trimmingCharacters(in: .whitespaces)
            if key.hasPrefix("search domain[") {
                search.append(value)
            } else if key.hasPrefix("nameserver[") {
                nameservers.append(value)
            } else if key == "domain" {
                domain = value
            } else if key == "flags" {
                flags = value.split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }.filter { !$0.isEmpty }
            } else if key == "if_index" {
                if let open = value.firstIndex(of: "("), let close = value.firstIndex(of: ")"), open < close {
                    interfaceName = String(value[value.index(after: open)..<close])
                }
            }
        }
        finish()
        return resolvers
    }
}

enum ManualDNSParser {
    static func parse(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.contains("There aren't any DNS Servers set") { return [] }
        return trimmed.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
    }
}

struct DHCPConfigurationFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case gatewayOutsideSubnet
        case duplicateRouter
        case duplicateDNS
        case dnsOutsideSubnet
        case serverIdentifierOutsideSubnet
        case shortLease
        case infiniteLease
        case missingLeaseTime
        case routerShadowed
        case noLease
        case searchDomainMismatch
        case manualDNSOverride
        case duplicateNameserver
        case linkLocalDNS
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct DHCPConfigurationAuditReport: Equatable, Sendable {
    let generatedAt: Date
    let interface: String
    let snapshot: DHCPConfigurationSnapshot?
    let resolvers: [DHCPSystemResolver]
    let manualDNS: [String]
    let findings: [DHCPConfigurationFinding]

    var caveat: String {
        String(
            localized:
                "Only the DHCP reply this Mac accepted is visible without root. Other DHCP servers on the segment, if any, were not observed. Findings are observations about this lease, not proof of a rogue server."
        )
    }
}

enum DHCPPacketParser {
    /// Parses the text form of `ipconfig getpacket <interface>`.
    static func parse(_ text: String, interface: String) -> DHCPConfigurationSnapshot? {
        var headers: [String: String] = [:]
        var options: [String: String] = [:]
        var inOptions = false
        var sawOption = false

        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed == "options:" || trimmed.hasPrefix("Options count is") {
                inOptions = true
                continue
            }
            if trimmed.hasPrefix("end (") { break }
            if inOptions {
                guard let colon = trimmed.firstIndex(of: ":") else { continue }
                let left = trimmed[..<colon].trimmingCharacters(in: .whitespaces)
                var value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("{"), value.hasSuffix("}") {
                    value = String(value.dropFirst().dropLast())
                }
                let name = left.split(separator: " ").first.map(String.init) ?? left
                options[name] = value
                sawOption = true
            } else if let equals = trimmed.firstIndex(of: "=") {
                let key = trimmed[..<equals].trimmingCharacters(in: .whitespaces)
                let value = trimmed[trimmed.index(after: equals)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        guard headers["yiaddr"] != nil || sawOption else { return nil }
        let routers = parseIPList(options["router"])
        let dns = parseIPList(options["domain_name_server"])
        let lease = options["lease_time"].flatMap(parseUInt32)
        let search = parseSearchList(options["domain_search"])
        let domain = options["domain_name"].flatMap { $0.isEmpty ? nil : $0 }
        return DHCPConfigurationSnapshot(
            interface: interface,
            assignedIPv4: headers["yiaddr"],
            subnetMask: options["subnet_mask"],
            routers: routers,
            dnsServers: dns,
            serverIdentifier: options["server_identifier"],
            leaseSeconds: lease,
            domainName: domain,
            domainSearch: search,
            hasClasslessStaticRoutes: options.keys.contains {
                $0 == "classless_static_route" || $0 == "rfc3442_classless_static_route"
            }
        )
    }

    private static func parseIPList(_ value: String?) -> [String] {
        guard let value, !value.isEmpty else { return [] }
        return value.split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    private static func parseSearchList(_ value: String?) -> [String] {
        guard let value, !value.isEmpty else { return [] }
        return value.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func parseUInt32(_ value: String) -> UInt32? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("0x") {
            return UInt32(trimmed.dropFirst(2), radix: 16)
        }
        return UInt32(trimmed)
    }
}

/// Bounded RFC 3397 parser for DHCP option 119. Returns nil for malformed
/// lists so callers never treat undecodable bytes as an empty list. Pointers
/// must point backwards to a completed name, which guarantees termination.
enum DHCPDomainSearchParser {
    static func parse(_ bytes: [UInt8]) -> [String]? {
        guard !bytes.isEmpty else { return nil }
        var names: [String] = []
        var readHead = 0
        var lastCompleted = 0
        while readHead < bytes.count {
            var cursor = readHead
            var nextHead = readHead
            var jumped = false
            var visited = Set<Int>()
            var labels: [String] = []
            var nameLength = 0
            var finished = false
            while true {
                guard cursor < bytes.count else { return nil }
                let byte = bytes[cursor]
                if byte & 0xC0 == 0xC0 {
                    guard cursor + 1 < bytes.count else { return nil }
                    let pointer = Int(byte & 0x3F) << 8 | Int(bytes[cursor + 1])
                    guard pointer < cursor, pointer < lastCompleted,
                        visited.insert(pointer).inserted
                    else { return nil }
                    if !jumped { nextHead = cursor + 2 }
                    jumped = true
                    cursor = pointer
                    continue
                }
                guard byte <= 63 else { return nil }
                if byte == 0 {
                    if !jumped { nextHead = cursor + 1 }
                    finished = true
                    break
                }
                let length = Int(byte)
                guard cursor + 1 + length <= bytes.count else { return nil }
                let label = String(decoding: bytes[(cursor + 1)..<(cursor + 1 + length)], as: UTF8.self)
                guard label.unicodeScalars.allSatisfy({ $0.value >= 0x21 && $0.value <= 0x7E }) else {
                    return nil
                }
                labels.append(label)
                nameLength += length + 1
                guard nameLength <= 255 else { return nil }
                cursor += 1 + length
            }
            guard finished, !labels.isEmpty else { return nil }
            names.append(labels.joined(separator: "."))
            lastCompleted = nextHead
            readHead = nextHead
            guard names.count <= 64 else { return nil }
        }
        return names
    }
}

enum DHCPConfigurationAuditAnalyzer {
    static func report(
        snapshot: DHCPConfigurationSnapshot?,
        interface: String,
        resolvers: [DHCPSystemResolver] = [],
        manualDNS: [String] = [],
        at now: Date = Date()
    ) -> DHCPConfigurationAuditReport {
        guard let snapshot else {
            let finding = DHCPConfigurationFinding(
                kind: .noLease,
                text: String(
                    localized:
                        "No DHCP lease was found for this interface. The service may use a static address or only IPv6."
                ))
            return DHCPConfigurationAuditReport(
                generatedAt: now, interface: interface, snapshot: nil, resolvers: resolvers,
                manualDNS: manualDNS, findings: [finding])
        }

        var findings: [DHCPConfigurationFinding] = []
        findings.append(
            DHCPConfigurationFinding(
                kind: .summary,
                text: String(
                    format: String(localized: "DHCP lease on %@: address %@; router %@; DNS %@."),
                    interface, snapshot.assignedIPv4 ?? "—",
                    snapshot.routers.isEmpty ? "—" : snapshot.routers.joined(separator: ", "),
                    snapshot.dnsServers.isEmpty ? "—" : snapshot.dnsServers.joined(separator: ", "))))

        let subnet = subnetMask(snapshot.subnetMask)
        let assigned = ipv4Value(snapshot.assignedIPv4)

        if let subnet, let assigned {
            let local = assigned & subnet.mask
            for router in snapshot.routers {
                if let value = ipv4Value(router), (value & subnet.mask) != local {
                    findings.append(
                        DHCPConfigurationFinding(
                            kind: .gatewayOutsideSubnet,
                            text: String(
                                format: String(localized: "Router %@ is outside the lease subnet %@."),
                                router, subnet.text)))
                }
            }
            for dns in snapshot.dnsServers {
                if let value = ipv4Value(dns), (value & subnet.mask) != local {
                    let label =
                        isPrivate(value)
                        ? String(localized: "outside the local subnet")
                        : String(localized: "a public resolver")
                    findings.append(
                        DHCPConfigurationFinding(
                            kind: .dnsOutsideSubnet,
                            text: String(
                                format: String(localized: "DNS server %@ is %@; DNS is allowed to be off-link."),
                                dns, label)))
                }
            }
            if let server = snapshot.serverIdentifier, let value = ipv4Value(server),
                (value & subnet.mask) != local
            {
                findings.append(
                    DHCPConfigurationFinding(
                        kind: .serverIdentifierOutsideSubnet,
                        text: String(
                            format: String(
                                localized:
                                    "DHCP server %@ is outside the lease subnet; this can be normal with a relay."),
                            server)))
            }
        }

        let duplicateRouters = duplicates(snapshot.routers)
        if !duplicateRouters.isEmpty {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .duplicateRouter,
                    text: String(
                        format: String(localized: "Router option repeats %@."),
                        duplicateRouters.sorted().joined(separator: ", "))))
        }
        let duplicateDNS = duplicates(snapshot.dnsServers)
        if !duplicateDNS.isEmpty {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .duplicateDNS,
                    text: String(
                        format: String(localized: "DNS option repeats %@."),
                        duplicateDNS.sorted().joined(separator: ", "))))
        }

        let linkLocal = Set(
            (snapshot.dnsServers + resolvers.flatMap(\.nameservers)).filter(isLinkLocalDNS)
        ).sorted()
        if !linkLocal.isEmpty {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .linkLocalDNS,
                    text: String(
                        format: String(
                            localized:
                                "%@ is a link-local DNS server. Link-local addresses are not meant for DNS and may mean a self-assigned address; reachability was not tested."
                        ),
                        linkLocal.joined(separator: ", "))))
        }

        let interfaceResolvers = resolvers.filter {
            $0.interfaceName?.caseInsensitiveCompare(interface) == .orderedSame
        }
        let effectiveSearch = Set(
            interfaceResolvers.flatMap(\.searchDomains).map(normalizedDomain)
        ).sorted()
        if !snapshot.domainSearch.isEmpty, !interfaceResolvers.isEmpty {
            let offered = Set(snapshot.domainSearch.map(normalizedDomain))
            if !offered.isSubset(of: Set(effectiveSearch)) {
                findings.append(
                    DHCPConfigurationFinding(
                        kind: .searchDomainMismatch,
                        text: String(
                            format: String(
                                localized:
                                    "DHCP offers search domains %@, but the effective resolver for %@ lists %@. A profile, VPN or manual search list can cause this."
                            ),
                            snapshot.domainSearch.joined(separator: ", "), interface,
                            effectiveSearch.isEmpty
                                ? String(localized: "none") : effectiveSearch.joined(separator: ", "))))
            }
        }

        if !manualDNS.isEmpty, Set(manualDNS) != Set(snapshot.dnsServers) {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .manualDNSOverride,
                    text: String(
                        format: String(
                            localized:
                                "Manual DNS servers are configured for %@ (%@); the DHCP reply offered %@. This is a supported override, not a fault."
                        ),
                        interface, manualDNS.joined(separator: ", "),
                        snapshot.dnsServers.isEmpty
                            ? String(localized: "none") : snapshot.dnsServers.joined(separator: ", "))))
        }

        var resolverUse: [String: Int] = [:]
        for resolver in resolvers {
            for server in Set(resolver.nameservers.map { $0.lowercased() }) {
                resolverUse[server, default: 0] += 1
            }
        }
        let repeated = resolverUse.filter { $0.value > 1 }.keys.sorted()
        if !repeated.isEmpty {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .duplicateNameserver,
                    text: String(
                        format: String(
                            localized:
                                "Nameserver %@ appears in several resolver entries. This is expected with split DNS or per-interface resolvers."
                        ),
                        repeated.joined(separator: ", "))))
        }

        if let lease = snapshot.leaseSeconds {
            if lease == UInt32.max {
                findings.append(
                    DHCPConfigurationFinding(
                        kind: .infiniteLease,
                        text: String(
                            localized:
                                "The DHCP reply carries an infinite lease. This is valid but unusual on networks that rotate addresses."
                        )))
            } else if lease < 300 {
                findings.append(
                    DHCPConfigurationFinding(
                        kind: .shortLease,
                        text: String(
                            format: String(localized: "Lease time is short: %d seconds."), lease)))
            }
        } else if snapshot.assignedIPv4 != nil, snapshot.serverIdentifier != nil {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .missingLeaseTime,
                    text: String(
                        localized:
                            "The DHCP reply has no lease time option. RFC 2131 requires it in an offer or acknowledgement."
                    )))
        }

        if snapshot.hasClasslessStaticRoutes {
            findings.append(
                DHCPConfigurationFinding(
                    kind: .routerShadowed,
                    text: String(
                        localized:
                            "A classless static routes option is present. Per RFC 3442, the router option is ignored when that option is present."
                    )))
        }

        return DHCPConfigurationAuditReport(
            generatedAt: now, interface: interface, snapshot: snapshot, resolvers: resolvers,
            manualDNS: manualDNS, findings: findings)
    }

    private static func normalizedDomain(_ value: String) -> String {
        var domain = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while domain.hasSuffix(".") { domain.removeLast() }
        return domain
    }

    private static func isLinkLocalDNS(_ value: String) -> Bool {
        let lower = value.lowercased()
        if lower.hasPrefix("fe80:") { return true }
        return lower.hasPrefix("169.254.")
    }

    private static func duplicates(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var repeated = Set<String>()
        for value in values {
            if !seen.insert(value).inserted { repeated.insert(value) }
        }
        return Array(repeated)
    }

    private static func ipv4Value(_ text: String?) -> UInt32? {
        guard let text else { return nil }
        let parts = text.split(separator: ".")
        guard parts.count == 4 else { return nil }
        var result: UInt32 = 0
        for part in parts {
            guard let value = UInt8(part) else { return nil }
            result = result << 8 | UInt32(value)
        }
        return result
    }

    private static func subnetMask(_ text: String?) -> (mask: UInt32, text: String)? {
        guard let text, let mask = ipv4Value(text) else { return nil }
        let prefix = mask.nonzeroBitCount
        return (mask, "\(text) (prefix /\(prefix))")
    }

    private static func isPrivate(_ value: UInt32) -> Bool {
        let first = value >> 24
        let second = (value >> 16) & 0xFF
        if first == 10 { return true }
        if first == 172, second >= 16, second <= 31 { return true }
        if first == 192, second == 168 { return true }
        if first == 169, second == 254 { return true }
        if first == 127 { return true }
        return false
    }
}
