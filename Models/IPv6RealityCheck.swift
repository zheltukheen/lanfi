import Foundation
import LanFiCore

/// One IPv6 address with the kernel flags macOS publishes for it. A flag that
/// is absent stays false; the check never turns an unknown flag into a claim.
struct IPv6AddressState: Equatable, Sendable {
    static let deprecatedFlag: UInt32 = 0x0010
    static let tentativeFlag: UInt32 = 0x0002
    static let duplicatedFlag: UInt32 = 0x0004
    static let autoconfFlag: UInt32 = 0x0040
    static let temporaryFlag: UInt32 = 0x0080
    static let dhcpv6Flag: UInt32 = 0x0100

    let address: String
    let prefixLength: Int?
    let isGlobal: Bool
    let isDeprecated: Bool
    let isTemporary: Bool
    let isSLAAC: Bool
    let isDHCPv6: Bool
    let isTentative: Bool
    let isDuplicated: Bool

    init(address: String, prefixLength: Int?, flags: UInt32) {
        let trimmed = address.lowercased().split(separator: "%").first.map(String.init) ?? address
        self.address = trimmed
        self.prefixLength = prefixLength
        self.isGlobal = Self.isGlobalUnicast(trimmed)
        self.isDeprecated = flags & Self.deprecatedFlag != 0
        self.isTentative = flags & Self.tentativeFlag != 0
        self.isDuplicated = flags & Self.duplicatedFlag != 0
        self.isSLAAC = flags & Self.autoconfFlag != 0
        self.isTemporary = flags & Self.temporaryFlag != 0
        self.isDHCPv6 = flags & Self.dhcpv6Flag != 0
    }

    static func isGlobalUnicast(_ address: String) -> Bool {
        guard let hextets = expandedHextets(address), let first = hextets.first else { return false }
        return (first & 0xE000) == 0x2000
    }

    /// The /64 key used to count distinct global prefixes. Temporary and stable
    /// addresses in one prefix share the key.
    var prefix64: String? {
        guard let hextets = Self.expandedHextets(address) else { return nil }
        return hextets.prefix(4).map { String(format: "%04x", $0) }.joined(separator: ":")
    }

    static func expandedHextets(_ address: String) -> [UInt16]? {
        let parts = address.split(separator: ":", omittingEmptySubsequences: false)
        var left: [UInt16] = []
        var right: [UInt16] = []
        var seenEmpty = false
        for (index, part) in parts.enumerated() {
            if part.isEmpty {
                if index == 0 || index == parts.count - 1 { continue }
                if seenEmpty { return nil }
                seenEmpty = true
                continue
            }
            guard let value = UInt16(part, radix: 16) else { return nil }
            if seenEmpty { right.append(value) } else { left.append(value) }
        }
        if !seenEmpty {
            return left.count == 8 ? left : nil
        }
        let missing = 8 - left.count - right.count
        guard missing >= 0 else { return nil }
        return left + Array(repeating: 0, count: missing) + right
    }
}

struct IPv6DefaultRoute: Equatable, Sendable {
    let gateway: String
    let interface: String
}

struct IPv6InterfaceSnapshot: Equatable, Sendable {
    let interface: String
    let addresses: [IPv6AddressState]
    /// The router macOS publishes for this interface, when one is present.
    let publishedRouter: String?
}

struct IPv6RealityFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case unavailable
        case missingDefaultRoute
        case routerNotInRoutes
        case defaultOnOtherInterface
        case multiplePrefixes
        case deprecatedOnly
        case addressModes
        case linkLocalDNS
        case noGlobalIPv6
        case clean
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct IPv6RealityReport: Equatable, Sendable {
    let interfaces: [IPv6InterfaceSnapshot]
    let defaultRoutes: [IPv6DefaultRoute]
    let dnsServers: [String]
    let routeTableReadable: Bool
    let interfacesReadable: Bool
    let findings: [IPv6RealityFinding]

    var globalAddressCount: Int {
        interfaces.reduce(0) { $0 + $1.addresses.filter(\.isGlobal).count }
    }

    var hasAnyIPv6: Bool {
        interfaces.contains { snapshot in
            snapshot.addresses.contains { !$0.address.isEmpty }
        }
    }
}

/// Checks the IPv6 configuration for inconsistencies that are visible without
/// root: a global address without a default route, a published router missing
/// from the kernel table, several prefixes with one default, deprecated-only
/// addresses, and IPv6 DNS context. It does not measure reachability, RA age
/// or which address a socket uses.
enum IPv6RealityCheck {
    static func report(
        interfaces: [IPv6InterfaceSnapshot],
        defaultRoutes: [IPv6DefaultRoute],
        dnsServers: [String],
        routeTableReadable: Bool = true,
        interfacesReadable: Bool = true
    ) -> IPv6RealityReport {
        var findings: [IPv6RealityFinding] = []

        if !interfacesReadable {
            findings.append(
                IPv6RealityFinding(
                    kind: .unavailable,
                    text: String(
                        localized:
                            "macOS did not report IPv6 interface state, so this check could not run."
                    )))
        }
        if !routeTableReadable {
            findings.append(
                IPv6RealityFinding(
                    kind: .unavailable,
                    text: String(
                        localized:
                            "The IPv6 route table could not be read, so default routes were not checked."
                    )))
        }

        if interfacesReadable {
            for snapshot in interfaces.sorted(by: { $0.interface < $1.interface }) {
                let globals = snapshot.addresses.filter(\.isGlobal)
                guard !globals.isEmpty else { continue }

                let hasDefaultHere = defaultRoutes.contains { $0.interface == snapshot.interface }
                if !hasDefaultHere, routeTableReadable {
                    if defaultRoutes.isEmpty {
                        findings.append(
                            IPv6RealityFinding(
                                kind: .missingDefaultRoute,
                                text: String(
                                    format: String(
                                        localized:
                                            "This Mac has a global IPv6 address on %@, but no IPv6 default route. IPv6-only sites and apps may fail; local IPv6 can still work."
                                    ), snapshot.interface)))
                    } else {
                        let elsewhere = Array(Set(defaultRoutes.map(\.interface))).sorted()
                            .joined(separator: ", ")
                        findings.append(
                            IPv6RealityFinding(
                                kind: .defaultOnOtherInterface,
                                text: String(
                                    format: String(
                                        localized:
                                            "IPv6 default routes exist on %@, not on %@. A VPN or another interface may carry IPv6; this is not called a fault."
                                    ), elsewhere, snapshot.interface)))
                    }
                    if let router = snapshot.publishedRouter, !router.isEmpty {
                        findings.append(
                            IPv6RealityFinding(
                                kind: .routerNotInRoutes,
                                text: String(
                                    format: String(
                                        localized:
                                            "macOS reports an IPv6 router on %@ (%@), but the route table has no default route for it. Configuration and routing disagree; the cause is not established."
                                    ), snapshot.interface, router)))
                    }
                }

                let activePrefixes = Set(
                    globals.filter { !$0.isDeprecated }.compactMap(\.prefix64))
                if activePrefixes.count > 1, defaultRoutes.count == 1 {
                    findings.append(
                        IPv6RealityFinding(
                            kind: .multiplePrefixes,
                            text: String(
                                format: String(
                                    localized:
                                        "%lld global IPv6 prefixes exist on %@ with one default route. On a multi-homed network this can be ambiguous; it is not proof of a fault."
                                ), activePrefixes.count, snapshot.interface)))
                }

                if globals.allSatisfy(\.isDeprecated) {
                    findings.append(
                        IPv6RealityFinding(
                            kind: .deprecatedOnly,
                            text: String(
                                format: String(
                                    localized:
                                        "All global IPv6 addresses on %@ are marked deprecated. This can be normal during prefix renumbering; new connections may avoid them."
                                ), snapshot.interface)))
                }

                let slaac = globals.filter(\.isSLAAC).count
                let dhcpv6 = globals.filter(\.isDHCPv6).count
                let temporary = globals.filter(\.isTemporary).count
                if slaac > 0 || dhcpv6 > 0 || temporary > 0 {
                    findings.append(
                        IPv6RealityFinding(
                            kind: .addressModes,
                            text: String(
                                format: String(
                                    localized:
                                        "IPv6 address modes on %@: %lld SLAAC, %lld DHCPv6, %lld temporary."
                                ), snapshot.interface, slaac, dhcpv6, temporary)))
                }
            }

            let anyGlobal = interfaces.contains { snapshot in
                snapshot.addresses.contains(where: \.isGlobal)
            }
            if !anyGlobal, routeTableReadable {
                findings.append(
                    IPv6RealityFinding(
                        kind: .noGlobalIPv6,
                        text: String(
                            localized:
                                "No global IPv6 address is configured on this Mac. IPv4-only networks are normal."
                        )))
            }
        }

        let linkLocalDNS = dnsServers.filter { server in
            let lower = server.lowercased()
            return lower.hasPrefix("fe80:") || lower.hasPrefix("fe9") || lower.hasPrefix("fea")
                || lower.hasPrefix("feb")
        }
        if !linkLocalDNS.isEmpty {
            findings.append(
                IPv6RealityFinding(
                    kind: .linkLocalDNS,
                    text: String(
                        format: String(
                            localized:
                                "A link-local IPv6 DNS server is configured (%@). This often comes from Router Advertisements, but the source is not proven."
                        ), linkLocalDNS.joined(separator: ", "))))
        }

        if findings.isEmpty {
            findings.append(
                IPv6RealityFinding(
                    kind: .clean,
                    text: String(
                        localized:
                            "No IPv6 configuration inconsistency was found. This does not prove IPv6 reachability."
                    )))
        }

        return IPv6RealityReport(
            interfaces: interfaces,
            defaultRoutes: defaultRoutes,
            dnsServers: dnsServers,
            routeTableReadable: routeTableReadable,
            interfacesReadable: interfacesReadable,
            findings: findings
        )
    }
}
