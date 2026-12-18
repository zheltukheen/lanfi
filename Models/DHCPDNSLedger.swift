import Foundation

/// Plain parsers for the DHCPv4 options macOS keeps in the dynamic store. A
/// malformed or absent option is "not supplied", never a zero-length value.
enum DHCPOptionDecoder {
    static func ipv4(_ data: Data) -> String? {
        guard data.count == 4 else { return nil }
        return data.map { String($0) }.joined(separator: ".")
    }

    static func ipv4List(_ data: Data) -> [String]? {
        guard !data.isEmpty, data.count % 4 == 0 else { return nil }
        return stride(from: 0, to: data.count, by: 4).map { offset in
            data[offset..<(offset + 4)].map { String($0) }.joined(separator: ".")
        }
    }

    static func string(_ data: Data) -> String? {
        let bytes = data.prefix { $0 != 0 }
        guard !bytes.isEmpty, let value = String(bytes: bytes, encoding: .utf8) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func seconds(_ data: Data) -> UInt32? {
        guard data.count == 4 else { return nil }
        return data.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    /// RFC 3397 option 119: DNS wire-format names with compression pointers
    /// relative to the start of the option data.
    static func searchDomains(_ data: Data) -> [String] {
        let bytes = [UInt8](data)
        var names: [String] = []
        var index = 0
        while index < bytes.count, names.count < 32 {
            let (name, next) = readName(bytes, at: index)
            if let name, !name.isEmpty { names.append(name) }
            if next <= index { break }
            index = next
        }
        return names
    }

    private static func readName(_ bytes: [UInt8], at start: Int) -> (String?, Int) {
        var labels: [String] = []
        var index = start
        var afterPointer: Int?
        var seen: Set<Int> = [start]
        var jumps = 0

        while index < bytes.count, jumps < 32 {
            let length = Int(bytes[index])
            if length == 0 {
                let next = afterPointer ?? (index + 1)
                return (labels.isEmpty ? nil : labels.joined(separator: "."), next)
            }
            if length & 0xC0 == 0xC0 {
                guard index + 1 < bytes.count else { return (nil, bytes.count) }
                let pointer = ((length & 0x3F) << 8) | Int(bytes[index + 1])
                if afterPointer == nil { afterPointer = index + 2 }
                guard pointer < bytes.count, !seen.contains(pointer) else {
                    return (nil, afterPointer ?? index + 2)
                }
                seen.insert(pointer)
                index = pointer
                jumps += 1
                continue
            }
            if length & 0xC0 != 0 { return (nil, index + 1) }
            let count = Int(length)
            guard index + 1 + count <= bytes.count else { return (nil, bytes.count) }
            let labelBytes = bytes[(index + 1)..<(index + 1 + count)]
            if let label = String(bytes: labelBytes, encoding: .utf8) { labels.append(label) }
            index += 1 + count
        }
        return (nil, afterPointer ?? index)
    }
}

/// One service's DHCPv4 lease next to the DNS servers the system actually
/// stores for that service. Static configuration and IPv6 DNS can legitimately
/// look different from the DHCP offer.
struct DHCPLeaseSnapshot: Identifiable, Equatable, Sendable {
    let serviceID: String
    let serviceName: String?
    let interfaceName: String?
    let isPrimaryIPv4: Bool
    let leaseStart: Date?
    let leaseExpiry: Date?
    let leaseSeconds: UInt32?
    let serverID: String?
    let offeredDNSServers: [String]
    let offeredDomainName: String?
    let offeredSearchDomains: [String]
    let stateDNSServers: [String]
    let manualDNSServers: [String]
    let stateSearchDomains: [String]
    let supplementalMatchDomains: [String]
    let supplementalDNSServers: [String]

    var id: String { serviceID }

    var displayName: String {
        if let serviceName, !serviceName.isEmpty { return serviceName }
        if let interfaceName, !interfaceName.isEmpty { return interfaceName }
        return serviceID
    }

    /// A start date with no expiry means an infinite lease; both nil means the
    /// service has no DHCPv4 lease data.
    var isInfiniteLease: Bool {
        leaseSeconds == UInt32.max || (leaseStart != nil && leaseExpiry == nil)
    }
    var hasManualOverride: Bool { !manualDNSServers.isEmpty }
    var hasDHCPLease: Bool { leaseStart != nil || leaseExpiry != nil || leaseSeconds != nil }
}

struct DHCPDNSLedger: Equatable, Sendable {
    let generatedAt: Date
    let primaryServiceID: String?
    let defaultDNSServers: [String]
    let defaultSearchDomains: [String]
    let leases: [DHCPLeaseSnapshot]

    static let empty = DHCPDNSLedger(
        generatedAt: .distantPast, primaryServiceID: nil, defaultDNSServers: [],
        defaultSearchDomains: [], leases: [])
}

struct DHCPDNSLedgerFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case noLease
        case expiringLease
        case manualOverride
        case offeredNotUsed
        case dnsMatches
        case splitDNS
        case ipv6DNS
    }

    let kind: Kind
    let serviceID: String?
    let text: String

    var id: String { "\(kind.rawValue)-\(serviceID ?? "global")-\(text)" }
}

/// Turns the ledger into plain findings. A mismatch is described with the
/// reasons that explain it; it is never called a DNS fault or hijack.
enum DHCPDNSLedgerAnalyzer {
    static let expiryWarningSeconds: TimeInterval = 600

    static func findings(for ledger: DHCPDNSLedger) -> [DHCPDNSLedgerFinding] {
        var findings: [DHCPDNSLedgerFinding] = []

        if ledger.leases.isEmpty {
            findings.append(
                DHCPDNSLedgerFinding(
                    kind: .noLease, serviceID: nil,
                    text: String(
                        localized:
                            "No active DHCPv4 lease was found. A service may use a static address or only IPv6; static DNS is not a DHCP failure."
                    )))
        }

        for lease in ledger.leases {
            if let expiry = lease.leaseExpiry {
                let remaining = expiry.timeIntervalSince(ledger.generatedAt)
                if remaining >= 0, remaining <= expiryWarningSeconds {
                    findings.append(
                        DHCPDNSLedgerFinding(
                            kind: .expiringLease, serviceID: lease.serviceID,
                            text: String(
                                format: String(
                                    localized:
                                        "The DHCPv4 lease on %@ expires in %lld seconds. Renewal is usually automatic; a failed renewal can drop the connection."
                                ), lease.displayName, Int(remaining))))
                }
            }

            if lease.hasManualOverride {
                let offered =
                    lease.offeredDNSServers.isEmpty
                    ? String(localized: "none offered") : lease.offeredDNSServers.joined(separator: ", ")
                findings.append(
                    DHCPDNSLedgerFinding(
                        kind: .manualOverride, serviceID: lease.serviceID,
                        text: String(
                            format: String(
                                localized:
                                    "Manual DNS servers are set on %@ (%@). The DHCP offer (%@) is not used while the manual override is active."
                            ), lease.displayName, lease.manualDNSServers.joined(separator: ", "),
                            offered)))
            } else if !lease.offeredDNSServers.isEmpty {
                let offered = Set(lease.offeredDNSServers)
                let active = Set(lease.stateDNSServers)
                if offered == active {
                    findings.append(
                        DHCPDNSLedgerFinding(
                            kind: .dnsMatches, serviceID: lease.serviceID,
                            text: String(
                                format: String(
                                    localized:
                                        "DHCP DNS matches the active resolver for %@."),
                                lease.displayName)))
                } else {
                    let activeText =
                        lease.stateDNSServers.isEmpty
                        ? String(localized: "none") : lease.stateDNSServers.joined(separator: ", ")
                    findings.append(
                        DHCPDNSLedgerFinding(
                            kind: .offeredNotUsed, serviceID: lease.serviceID,
                            text: String(
                                format: String(
                                    localized:
                                        "DHCP offers DNS %@ on %@, but the active service resolver uses %@. A manual override, VPN, IPv6 DNS or another primary service can explain this."
                                ), lease.offeredDNSServers.joined(separator: ", "),
                                lease.displayName, activeText)))
                }
            }

            if !lease.supplementalMatchDomains.isEmpty {
                let servers =
                    lease.supplementalDNSServers.isEmpty
                    ? String(localized: "no extra servers listed")
                    : lease.supplementalDNSServers.joined(separator: ", ")
                findings.append(
                    DHCPDNSLedgerFinding(
                        kind: .splitDNS, serviceID: lease.serviceID,
                        text: String(
                            format: String(
                                localized:
                                    "Split DNS on %@ uses extra resolvers for %@: %@."),
                            lease.displayName,
                            lease.supplementalMatchDomains.joined(separator: ", "), servers)))
            }
        }

        let ipv6DNS = ledger.defaultDNSServers.filter { $0.contains(":") }
        if !ipv6DNS.isEmpty {
            findings.append(
                DHCPDNSLedgerFinding(
                    kind: .ipv6DNS, serviceID: nil,
                    text: String(
                        format: String(
                            localized:
                                "The default resolver includes IPv6 servers (%@). These can come from Router Advertisements or DHCPv6, not from the DHCPv4 lease."
                        ), ipv6DNS.joined(separator: ", "))))
        }

        return findings
    }
}
