import Foundation

struct NCService: Equatable, Sendable {
    let name: String
    let status: String
    let enabled: Bool
    let type: String

    var isConnected: Bool { status.caseInsensitiveCompare("Connected") == .orderedSame }
}

enum NCServiceParser {
    static func parse(_ text: String) -> [NCService] {
        var services: [NCService] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("("), trimmed.contains("\"") else { continue }
            guard let openStatus = trimmed.firstIndex(of: "("),
                let closeStatus = trimmed[openStatus...].firstIndex(of: ")")
            else { continue }
            let status = String(trimmed[trimmed.index(after: openStatus)..<closeStatus])
            let enabled = trimmed.hasPrefix("*")
            guard let firstQuote = trimmed.firstIndex(of: "\""),
                let lastQuote = trimmed.lastIndex(of: "\""),
                firstQuote < lastQuote
            else { continue }
            let name = String(trimmed[trimmed.index(after: firstQuote)..<lastQuote])
                .trimmingCharacters(in: .whitespaces)
            var type = ""
            if let openBracket = trimmed.lastIndex(of: "["),
                let closeBracket = trimmed.lastIndex(of: "]"), openBracket < closeBracket
            {
                type = String(trimmed[trimmed.index(after: openBracket)..<closeBracket])
            }
            services.append(
                NCService(name: name, status: status, enabled: enabled, type: type))
        }
        return services
    }
}

struct NetworkInfoSnapshot: Equatable, Sendable {
    let interfaceOrder: [String]
    let ipv4Primary: String?
    let ipv6Primary: String?
    let hasVPNServerHint: Bool

    static let empty = NetworkInfoSnapshot(
        interfaceOrder: [], ipv4Primary: nil, ipv6Primary: nil, hasVPNServerHint: false)
}

enum NetworkInfoParser {
    static func parse(_ text: String) -> NetworkInfoSnapshot {
        var order: [String] = []
        var ipv4: String? = nil
        var ipv6: String? = nil
        var hasVPNServer = false
        var sectionIsIPv6 = false
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("IPv4 network interface information") {
                sectionIsIPv6 = false
                continue
            }
            if trimmed.hasPrefix("IPv6 network interface information") {
                sectionIsIPv6 = true
                continue
            }
            if trimmed.hasPrefix("Network interfaces:") {
                let rest = trimmed.dropFirst("Network interfaces:".count)
                order = rest.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
                continue
            }
            if trimmed.lowercased().contains("vpn server") { hasVPNServer = true }
            if let colon = trimmed.firstIndex(of: ":"),
                trimmed.contains("flags"),
                trimmed.contains(" : ")
            {
                // Interface lines look like `   utun0 : flags : ...`.
                let candidate = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                if !candidate.isEmpty, !candidate.contains(" ") {
                    if sectionIsIPv6, ipv6 == nil { ipv6 = candidate }
                    if !sectionIsIPv6, ipv4 == nil { ipv4 = candidate }
                }
            }
        }
        return NetworkInfoSnapshot(
            interfaceOrder: order, ipv4Primary: ipv4, ipv6Primary: ipv6,
            hasVPNServerHint: hasVPNServer)
    }
}

struct TunnelInterfaceInfo: Equatable, Sendable {
    let name: String
    let addresses: [String]
    let flags: [String]
}

enum TunnelInterfaceParser {
    private static let excludedPrefixes = [
        "gif", "stf", "awdl", "llw", "p2p", "anpi", "ap", "bridge", "lo", "en",
    ]

    static func parse(_ text: String) -> [TunnelInterfaceInfo] {
        var result: [TunnelInterfaceInfo] = []
        var name: String? = nil
        var flags: [String] = []
        var addresses: [String] = []

        func flush() {
            defer {
                name = nil
                flags = []
                addresses = []
            }
            guard let name, TunnelInterface.isTunnel(name) else { return }
            guard !excludedPrefixes.contains(where: { name.hasPrefix($0) }) else { return }
            let required: Set<String> = ["UP", "RUNNING", "POINTOPOINT"]
            guard required.isSubset(of: Set(flags)) else { return }
            guard !addresses.isEmpty else { return }
            result.append(TunnelInterfaceInfo(name: name, addresses: addresses, flags: flags))
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if !line.isEmpty, !line.hasPrefix("inet"), !line.hasPrefix("option"),
                !line.hasPrefix("nd6"), !line.hasPrefix("ether"), !line.hasPrefix("media"),
                !line.hasPrefix("status"), !line.hasPrefix("description"),
                let colon = line.firstIndex(of: ":"),
                line.contains("flags="),
                !line.hasPrefix("flags=")
            {
                flush()
                let header = String(line[..<colon])
                name = header.split(separator: " ").first.map(String.init)
                if let open = line.firstIndex(of: "<"), let close = line.lastIndex(of: ">"),
                    open < close
                {
                    flags = line[line.index(after: open)..<close].split(separator: ",").map(
                        String.init)
                }
                continue
            }
            if line.hasPrefix("inet "), let address = line.split(separator: " ").dropFirst().first {
                addresses.append(String(address))
            } else if line.hasPrefix("inet6 "),
                let address = line.split(separator: " ").dropFirst().first
            {
                let text = String(address)
                if !text.lowercased().hasPrefix("fe80:") { addresses.append(text) }
            }
        }
        flush()
        return result
    }
}

struct VPNRouteEntry: Equatable, Sendable {
    let destination: String
    let gateway: String
    let flags: String
    let interface: String
}

enum VPNRouteTableParser {
    private static let interfacePattern = #"^(utun|ppp|ipsec|tun|tap|en|lo|bridge|awdl|llw|gif|stf|anpi|ap)\d+$"#

    static func parse(_ text: String) -> [VPNRouteEntry] {
        let regex = try? NSRegularExpression(pattern: interfacePattern)
        var routes: [VPNRouteEntry] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let fields = rawLine.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard fields.count >= 4 else { continue }
            guard
                let netifIndex = fields.firstIndex(where: { field in
                    guard let regex else { return false }
                    let range = NSRange(field.startIndex..., in: field)
                    return regex.firstMatch(in: field, range: range) != nil
                }), netifIndex >= 3
            else { continue }
            let flags = fields[netifIndex - 1]
            guard flags.count >= 1, flags.allSatisfy({ $0.isLetter }) else { continue }
            routes.append(
                VPNRouteEntry(
                    destination: fields[0], gateway: fields[1], flags: flags,
                    interface: fields[netifIndex]))
        }
        return routes
    }
}

struct RouteGetResult: Equatable, Sendable {
    let destination: String?
    let gateway: String?
    let interface: String?
}

enum RouteGetParser {
    static func parse(_ text: String) -> RouteGetResult? {
        if text.contains("not in table") || text.contains("writing to routing socket") {
            return nil
        }
        var destination: String? = nil
        var gateway: String? = nil
        var interface: String? = nil
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("destination:") {
                destination = line.dropFirst("destination:".count).trimmingCharacters(
                    in: .whitespaces)
            } else if line.hasPrefix("gateway:") {
                gateway = line.dropFirst("gateway:".count).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("interface:") {
                interface = line.dropFirst("interface:".count).trimmingCharacters(in: .whitespaces)
            }
        }
        guard interface != nil else { return nil }
        return RouteGetResult(destination: destination, gateway: gateway, interface: interface)
    }
}

struct SplitDNSResolver: Equatable, Sendable {
    let section: String
    let domain: String?
    let nameservers: [String]
    let interface: String?
    let flags: [String]

    var isScoped: Bool { flags.contains { $0.lowercased().contains("scoped") } }
    var isSupplemental: Bool { flags.contains { $0.lowercased().contains("supplemental") } }
    var isTunnel: Bool { interface.map(TunnelInterface.isTunnel) ?? false }
}

enum SplitDNSParser {
    private static let noiseDomains: Set<String> = [
        "local", "254.169.in-addr.arpa", "8.e.f.ip6.arpa", "9.e.f.ip6.arpa",
        "a.e.f.ip6.arpa", "b.e.f.ip6.arpa",
    ]

    static func parse(_ text: String) -> [SplitDNSResolver] {
        var resolvers: [SplitDNSResolver] = []
        var section = "default"
        var domain: String? = nil
        var servers: [String] = []
        var interface: String? = nil
        var flags: [String] = []
        var active = false

        func flush() {
            guard active, domain != nil || interface != nil else {
                domain = nil
                servers = []
                interface = nil
                flags = []
                return
            }
            resolvers.append(
                SplitDNSResolver(
                    section: section, domain: domain, nameservers: servers,
                    interface: interface, flags: flags))
            domain = nil
            servers = []
            interface = nil
            flags = []
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("DNS configuration") {
                flush()
                active = false
                section = trimmed.contains("scoped") ? "scoped" : "default"
                continue
            }
            if trimmed.hasPrefix("resolver #") {
                flush()
                active = true
                continue
            }
            guard active, let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(
                in: .whitespaces)
            if key == "domain" {
                domain = value
            } else if key.hasPrefix("nameserver[") {
                if !value.isEmpty { servers.append(value) }
            } else if key == "if_index" {
                if let open = value.firstIndex(of: "("), let close = value.lastIndex(of: ")"),
                    open < close
                {
                    interface = String(value[value.index(after: open)..<close])
                }
            } else if key == "flags" {
                flags = value.split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
            }
        }
        flush()
        return resolvers.filter { resolver in
            guard let domain = resolver.domain?.lowercased() else { return true }
            return !noiseDomains.contains(domain)
        }
    }
}

struct VPNRoutingFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case tunnelObserved
        case fullTunnel
        case splitRouting
        case vpnServiceConnected
        case splitDNS
        case scopedDNS
        case attributionUnknown
        case noTunnel
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct VPNRoutingReport: Equatable, Sendable {
    let generatedAt: Date
    let services: [NCService]
    let networkInfo: NetworkInfoSnapshot
    let tunnels: [TunnelInterfaceInfo]
    let routes: [VPNRouteEntry]
    let resolvers: [SplitDNSResolver]
    let publicRoute: RouteGetResult?
    let findings: [VPNRoutingFinding]

    var connectedServices: [NCService] { services.filter(\.isConnected) }

    var caveat: String {
        String(
            localized:
                "Local configuration snapshot only: scutil, ifconfig, route and netstat describe configured routes and resolvers, not observed packets or queries. Absence of a listed VPN service does not show that no VPN is active."
        )
    }
}

enum VPNRoutingAuditAnalyzer {
    static func report(
        services: [NCService] = [],
        networkInfo: NetworkInfoSnapshot = .empty,
        tunnels: [TunnelInterfaceInfo] = [],
        routes: [VPNRouteEntry] = [],
        resolvers: [SplitDNSResolver] = [],
        publicRoute: RouteGetResult? = nil,
        at now: Date = Date()
    ) -> VPNRoutingReport {
        var findings: [VPNRoutingFinding] = []
        let connected = services.filter(\.isConnected)
        let tunnelNames = Set(tunnels.map(\.name)).union(
            routes.map(\.interface).filter(TunnelInterface.isTunnel))
        let inetRoutes = routes
        let defaultTunnel = inetRoutes.first {
            $0.destination == "default" && TunnelInterface.isTunnel($0.interface)
        }?.interface
        let shadowTunnel = shadowDefaultTunnel(in: inetRoutes)
        let effectiveTunnel = defaultTunnel ?? shadowTunnel
        let tunnelRoutes = inetRoutes.filter {
            TunnelInterface.isTunnel($0.interface) && $0.destination != "default"
                && !isShadowDefault($0.destination)
        }
        let primaryOrderTunnel = networkInfo.interfaceOrder.first.map(TunnelInterface.isTunnel) ?? false
        let publicRouteTunnel = publicRoute?.interface.map(TunnelInterface.isTunnel) == true
        let fullTunnel = effectiveTunnel != nil || (primaryOrderTunnel && publicRouteTunnel)

        let summary = String(
            format: String(
                localized:
                    "VPN services connected: %d of %d; tunnel interfaces up: %d; public route uses %@."),
            connected.count, services.count, tunnels.count, publicRoute?.interface ?? "—")
        findings.append(VPNRoutingFinding(kind: .summary, text: summary))

        if let service = connected.first {
            findings.append(
                VPNRoutingFinding(
                    kind: .vpnServiceConnected,
                    text: String(
                        format: String(
                            localized:
                                "Network Configuration lists %@ as Connected (%@). This is a service state, not proof of the traffic path."
                        ),
                        service.name, service.type.isEmpty ? "VPN" : service.type)))
        }

        for tunnel in tunnels {
            findings.append(
                VPNRoutingFinding(
                    kind: .tunnelObserved,
                    text: String(
                        format: String(
                            localized:
                                "Tunnel-like interface %@ is up with %d address(es). Activity attribution was not measured."
                        ),
                        tunnel.name, tunnel.addresses.count)))
        }

        if let effectiveTunnel {
            if fullTunnel {
                findings.append(
                    VPNRoutingFinding(
                        kind: .fullTunnel,
                        text: String(
                            format: String(
                                localized:
                                    "IPv4 routes are consistent with full-tunnel routing through %@. Shadow-default routes (0/1 and 128.0.0.0/1) count even when the default route stays on the physical interface."
                            ),
                            effectiveTunnel)))
            }
        } else if !tunnelRoutes.isEmpty {
            let names = Set(tunnelRoutes.map(\.interface)).sorted().joined(separator: ", ")
            findings.append(
                VPNRoutingFinding(
                    kind: .splitRouting,
                    text: String(
                        format: String(
                            localized:
                                "Tunnel-like interface(s) %@ carry specific IPv4 routes while the default route does not use a tunnel. This is consistent with split routing, not with a leak."
                        ),
                        names)))
        } else if tunnels.isEmpty {
            findings.append(
                VPNRoutingFinding(
                    kind: .noTunnel,
                    text: String(
                        localized:
                            "No tunnel-like interface with a usable address is currently observed. This does not cover every VPN client."
                    )))
        }

        let splitResolvers = resolvers.filter { resolver in
            guard let domain = resolver.domain, !domain.isEmpty else { return false }
            return resolver.isSupplemental || resolver.isTunnel || resolver.section == "scoped"
        }
        if !splitResolvers.isEmpty {
            let domains = splitResolvers.compactMap { $0.domain }.sorted()
            findings.append(
                VPNRoutingFinding(
                    kind: .splitDNS,
                    text: String(
                        format: String(
                            localized:
                                "Domain-specific resolvers are configured for %@. That is split DNS; ordinary queries are not assumed to use these resolvers."
                        ),
                        domains.joined(separator: ", "))))
        }
        let scopedTunnelResolvers = resolvers.filter {
            $0.section == "scoped" && $0.isTunnel
        }
        if !scopedTunnelResolvers.isEmpty {
            let interfaces = Set(scopedTunnelResolvers.compactMap(\.interface)).sorted()
                .joined(separator: ", ")
            findings.append(
                VPNRoutingFinding(
                    kind: .scopedDNS,
                    text: String(
                        format: String(
                            localized:
                                "Scoped resolvers are bound to %@. They serve interface-scoped queries; ordinary application lookups may not use them."
                        ),
                        interfaces)))
        }

        if !connected.isEmpty, tunnelNames.isEmpty, tunnels.isEmpty {
            findings.append(
                VPNRoutingFinding(
                    kind: .attributionUnknown,
                    text: String(
                        localized:
                            "A VPN service reports Connected, but no tunnel-like interface was matched. Interface mapping is unknown."
                    )))
        }

        return VPNRoutingReport(
            generatedAt: now, services: services, networkInfo: networkInfo, tunnels: tunnels,
            routes: routes, resolvers: resolvers, publicRoute: publicRoute, findings: findings)
    }

    private static func isShadowDefault(_ destination: String) -> Bool {
        destination == "0/1" || destination == "0.0.0.0/1"
            || destination == "128.0/1" || destination == "128.0.0.0/1"
    }

    private static func shadowDefaultTunnel(in routes: [VPNRouteEntry]) -> String? {
        let zeros = routes.first {
            ($0.destination == "0/1" || $0.destination == "0.0.0.0/1")
                && TunnelInterface.isTunnel($0.interface)
        }?.interface
        let halves = routes.first {
            ($0.destination == "128.0/1" || $0.destination == "128.0.0.0/1")
                && TunnelInterface.isTunnel($0.interface)
        }?.interface
        guard zeros != nil, zeros == halves else { return nil }
        return zeros
    }
}
