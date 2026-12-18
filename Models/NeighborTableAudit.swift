import Foundation

struct NeighborEntry: Identifiable, Equatable, Sendable {
    enum Family: String, Equatable, Sendable {
        case ipv4
        case ipv6
    }

    let family: Family
    let ip: String
    let mac: String?
    let interface: String?
    let state: String?
    let isIncomplete: Bool
    let isPermanent: Bool

    var id: String { "\(family.rawValue)|\(ip)|\(interface ?? "")|\(mac ?? "")" }

    var isLocallyAdministered: Bool {
        guard let first = mac?.prefix(2), let byte = UInt8(first, radix: 16) else { return false }
        return byte & 0x02 != 0
    }

    var isMulticast: Bool {
        guard let first = mac?.prefix(2), let byte = UInt8(first, radix: 16) else { return false }
        return byte & 0x01 != 0
    }

    var isMalformed: Bool { mac == nil && !isIncomplete }
}

struct NeighborFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case duplicateIP
        case incomplete
        case locallyAdministered
        case malformed
        case empty
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct NeighborTableAuditReport: Equatable, Sendable {
    let generatedAt: Date
    let ipv4: [NeighborEntry]
    let ipv6: [NeighborEntry]
    let findings: [NeighborFinding]

    var entries: [NeighborEntry] { ipv4 + ipv6 }
    var incompleteCount: Int { entries.filter(\.isIncomplete).count }

    var caveat: String {
        String(
            localized:
                "Read from the kernel ARP and NDP tables without root. Entries can be stale, and a locally administered address is normal for privacy features; it is not evidence of spoofing."
        )
    }
}

enum ARPTableParser {
    /// Parses `arp -an` lines such as
    /// `? (192.168.1.1) at aa:bb:cc:dd:ee:ff on en0 ifscope [ethernet]`.
    static func parse(_ text: String) -> [NeighborEntry] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let open = trimmed.firstIndex(of: "("),
                let close = trimmed.firstIndex(of: ")"),
                open < close
            else { return nil }
            let ip = String(trimmed[trimmed.index(after: open)..<close])
            guard !ip.isEmpty else { return nil }
            let rest = trimmed[trimmed.index(after: close)...]
            let tokens = rest.split(separator: " ").map(String.init)
            guard let atIndex = tokens.firstIndex(of: "at"), atIndex + 1 < tokens.count else {
                return nil
            }
            let address = tokens[atIndex + 1]
            let incomplete = address == "(incomplete)"
            let mac = incomplete ? nil : normalizeMAC(address)
            var interface: String? = nil
            if let onIndex = tokens.firstIndex(of: "on"), onIndex + 1 < tokens.count {
                interface = tokens[onIndex + 1]
            }
            return NeighborEntry(
                family: .ipv4,
                ip: ip,
                mac: mac,
                interface: interface,
                state: nil,
                isIncomplete: incomplete,
                isPermanent: tokens.contains("permanent")
            )
        }
    }

    static func normalizeMAC(_ value: String) -> String? {
        let parts = value.lowercased().split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 6,
            parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isHexDigit) })
        else { return nil }
        return parts.joined(separator: ":")
    }
}

enum NDPTableParser {
    /// Parses `ndp -an` lines such as
    /// `fe80::1%en0 if=en0 flags=... lladdr aa:bb:cc:dd:ee:ff router REACHABLE`.
    static func parse(_ text: String) -> [NeighborEntry] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let tokens = line.split(separator: " ").map(String.init)
            guard let rawIP = tokens.first, rawIP.contains(":") else { return nil }
            let parts = rawIP.split(separator: "%", maxSplits: 1).map(String.init)
            let ip = parts[0]
            var interface: String? = parts.count > 1 ? parts[1] : nil
            var mac: String? = nil
            var incomplete = false
            var state: String? = nil
            var index = 1
            while index < tokens.count {
                let token = tokens[index]
                if token.hasPrefix("if=") {
                    interface = String(token.dropFirst(3))
                } else if token == "lladdr", index + 1 < tokens.count {
                    let address = tokens[index + 1]
                    if address == "(incomplete)" {
                        incomplete = true
                    } else {
                        mac = ARPTableParser.normalizeMAC(address)
                    }
                    index += 1
                } else if token == token.uppercased(), token.count > 1,
                    token.allSatisfy({ $0.isLetter || $0 == "-" })
                {
                    state = token
                }
                index += 1
            }
            return NeighborEntry(
                family: .ipv6,
                ip: ip,
                mac: mac,
                interface: interface,
                state: state,
                isIncomplete: incomplete,
                isPermanent: tokens.contains("permanent")
            )
        }
    }
}

enum NeighborTableAuditAnalyzer {
    static func report(
        ipv4: [NeighborEntry],
        ipv6: [NeighborEntry],
        at now: Date = Date()
    ) -> NeighborTableAuditReport {
        let entries = ipv4 + ipv6
        var findings: [NeighborFinding] = []

        if entries.isEmpty {
            findings.append(
                NeighborFinding(
                    kind: .empty,
                    text: String(
                        localized: "No ARP or NDP entries were returned. The tables can be empty on a quiet network.")))
            return NeighborTableAuditReport(
                generatedAt: now, ipv4: ipv4, ipv6: ipv6, findings: findings)
        }

        findings.append(
            NeighborFinding(
                kind: .summary,
                text: String(
                    format: String(localized: "%d IPv4 and %d IPv6 neighbors; %d incomplete."),
                    ipv4.count, ipv6.count, entries.filter(\.isIncomplete).count)))

        var byAddress: [String: [NeighborEntry]] = [:]
        for entry in entries {
            byAddress["\(entry.family.rawValue)|\(entry.ip)", default: []].append(entry)
        }
        for group in byAddress.values {
            let macs = Set(group.compactMap(\.mac))
            guard macs.count > 1, let ip = group.first?.ip else { continue }
            let list = macs.sorted().joined(separator: ", ")
            findings.append(
                NeighborFinding(
                    kind: .duplicateIP,
                    text: String(
                        format: String(localized: "IP %@ maps to %d different link-layer addresses: %@."),
                        ip, macs.count, list)))
        }

        let incomplete = entries.filter(\.isIncomplete).count
        if incomplete > 0 {
            findings.append(
                NeighborFinding(
                    kind: .incomplete,
                    text: String(
                        format: String(localized: "%d neighbor entries have no link-layer address yet."),
                        incomplete)))
        }

        let locallyAdministered = entries.filter(\.isLocallyAdministered).count
        if locallyAdministered > 0 {
            findings.append(
                NeighborFinding(
                    kind: .locallyAdministered,
                    text: String(
                        format: String(
                            localized:
                                "%d neighbors use a locally administered address. This is normal for private Wi-Fi addresses and is not evidence of spoofing."
                        ),
                        locallyAdministered)))
        }

        let malformed = entries.filter(\.isMalformed).count
        if malformed > 0 {
            findings.append(
                NeighborFinding(
                    kind: .malformed,
                    text: String(
                        format: String(localized: "%d neighbor entries have an unreadable link-layer address."),
                        malformed)))
        }

        return NeighborTableAuditReport(
            generatedAt: now, ipv4: ipv4, ipv6: ipv6, findings: findings)
    }
}
