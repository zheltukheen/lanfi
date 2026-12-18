import Foundation

struct TCPIPInterfaceCounters: Equatable, Sendable {
    let name: String
    let ipackets: UInt64
    let ierrors: UInt64
    let ibytes: UInt64
    let opackets: UInt64
    let oerrors: UInt64
    let obytes: UInt64
    let collisions: UInt64
    let drops: UInt64
}

struct TCPIPMbufCounters: Equatable, Sendable {
    let mbufsInUse: UInt64?
    let mbufsTotal: UInt64?
    let memoryDenied: UInt64
    let memoryDelayed: UInt64
}

struct TCPIPStackSnapshot: Equatable, Sendable {
    let capturedAt: Date
    let ip: [String: UInt64]
    let ip6: [String: UInt64]
    let udp: [String: UInt64]
    let icmp6: [String: UInt64]
    let interface: TCPIPInterfaceCounters?
    let mbuf: TCPIPMbufCounters?
}

/// Parses `netstat -s -p <proto>`. The section header must match the requested
/// protocol because `netstat` exits 0 even for an unknown `-p` and then prints
/// the whole protocol dump.
enum NetstatProtocolParser {
    static func parse(_ text: String, expectedSection: String) -> [String: UInt64]? {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        let header = expectedSection.lowercased() + ":"
        guard lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).lowercased() == header })
        else { return nil }
        var result: [String: UInt64] = [:]
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let space = trimmed.firstIndex(where: { $0 == " " || $0 == "\t" }) else {
                continue
            }
            guard let value = UInt64(trimmed[..<space]) else { continue }
            let label = normalize(String(trimmed[space...]))
            guard !label.isEmpty else { continue }
            result[label] = value
        }
        return result
    }

    static func normalize(_ label: String) -> String {
        label.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}

enum NetstatInterfaceParser {
    /// Only the `<Link#n>` row has the complete, non-duplicated counter set.
    /// IP address rows repeat interface-wide totals and show dashes for errors.
    static func parse(_ text: String) -> TCPIPInterfaceCounters? {
        for line in text.split(whereSeparator: \.isNewline) {
            let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
            // The Address column can be empty (utun, some virtual links), so
            // the eight counters are read from the end of the row instead of
            // from fixed indices after the header.
            guard tokens.count >= 11, tokens[2].hasPrefix("<Link#") else { continue }
            var name = tokens[0]
            if name.hasSuffix("*") { name.removeLast() }
            let counters = Array(tokens.suffix(8))
            guard
                let ipackets = UInt64(counters[0]),
                let ierrors = UInt64(counters[1]),
                let ibytes = UInt64(counters[2]),
                let opackets = UInt64(counters[3]),
                let oerrors = UInt64(counters[4]),
                let obytes = UInt64(counters[5]),
                let collisions = UInt64(counters[6]),
                let signedDrops = Int64(counters[7]), signedDrops >= 0
            else { continue }
            let drops = UInt64(signedDrops)
            return TCPIPInterfaceCounters(
                name: name, ipackets: ipackets, ierrors: ierrors, ibytes: ibytes,
                opackets: opackets, oerrors: oerrors, obytes: obytes, collisions: collisions,
                drops: drops)
        }
        return nil
    }
}

enum NetstatMbufParser {
    static func parse(_ text: String) -> TCPIPMbufCounters? {
        var inUse: UInt64?
        var total: UInt64?
        var denied: UInt64 = 0
        var delayed: UInt64 = 0
        var sawLine = false
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let pair = leadingPair(trimmed, containing: " mbufs in use") {
                inUse = pair.0
                total = pair.1
                sawLine = true
            } else if let value = leadingNumber(trimmed, containing: "requests for memory denied") {
                denied = value
                sawLine = true
            } else if let value = leadingNumber(trimmed, containing: "requests for memory delayed") {
                delayed = value
                sawLine = true
            } else if leadingNumber(trimmed, containing: "KB allocated to network") != nil {
                sawLine = true
            }
        }
        guard sawLine else { return nil }
        return TCPIPMbufCounters(
            mbufsInUse: inUse, mbufsTotal: total, memoryDenied: denied, memoryDelayed: delayed)
    }

    private static func leadingPair(_ line: String, containing marker: String) -> (UInt64, UInt64)? {
        guard let range = line.range(of: marker) else { return nil }
        let prefix = line[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
        let parts = prefix.split(separator: "/")
        guard parts.count == 2,
            let first = UInt64(parts[0].trimmingCharacters(in: .whitespaces)),
            let second = UInt64(parts[1].trimmingCharacters(in: .whitespaces))
        else { return nil }
        return (first, second)
    }

    private static func leadingNumber(_ line: String, containing marker: String) -> UInt64? {
        guard let range = line.range(of: marker) else { return nil }
        let prefix = line[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
        guard let token = prefix.split(whereSeparator: \.isWhitespace).first else { return nil }
        return UInt64(token)
    }
}

struct TCPIPStackDelta: Equatable, Sendable {
    let ipReceived: UInt64
    let ipSent: UInt64
    let ipBadHeaderChecksums: UInt64
    let ipOutputDrops: UInt64
    let ipNoRoute: UInt64
    let ip6Received: UInt64
    let ip6Sent: UInt64
    let ip6BadHeaderChecksums: UInt64
    let udpReceived: UInt64
    let udpSent: UInt64
    let udpBadChecksum: UInt64
    let udpNoSocket: UInt64
    let udpFullBuffer: UInt64
    let icmp6BadChecksum: UInt64
    let icmp6RateLimited: UInt64
    let interfaceInputErrors: UInt64
    let interfaceOutputErrors: UInt64
    let interfaceCollisions: UInt64
    let interfaceDrops: UInt64
    let mbufDenied: UInt64
    let mbufInUse: UInt64?
    let counterResets: Int
}

struct TCPIPStackFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case checksum
        case outputDrop
        case udpIssue
        case icmp6RateLimit
        case icmp6Error
        case interfaceIssue
        case mbufDenied
        case counterReset
        case tcpUnavailable
        case quiet
        case unavailable
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct TCPIPStackAuditReport: Equatable, Sendable {
    let baselineAt: Date
    let currentAt: Date
    let interfaceName: String?
    let ipMeasured: Bool
    let ip6Measured: Bool
    let udpMeasured: Bool
    let icmp6Measured: Bool
    let delta: TCPIPStackDelta
    let findings: [TCPIPStackFinding]

    var duration: TimeInterval { max(0, currentAt.timeIntervalSince(baselineAt)) }

    var caveat: String {
        String(
            localized:
                "IPv4, IPv6, UDP, ICMPv6 and interface counters are host-wide aggregates since boot. They are not per-connection or per-app. On macOS errors are ill-defined, checksum offload can hide corruption, and interface counters come from the driver. Counter decreases are treated as a reset."
        )
    }
}

/// Reads unprivileged `netstat` counters and compares two snapshots. TCP
/// counters are deliberately never shown as measured: macOS returns an
/// all-zero TCP block to non-root processes.
enum TCPIPStackAuditAnalyzer {
    private static let tcpUnavailableText = String(
        localized:
            "TCP counters were not measured: macOS returns an all-zero TCP statistics block to processes without root. A zero TCP block does not mean the stack is healthy."
    )

    static func report(
        baseline: TCPIPStackSnapshot,
        current: TCPIPStackSnapshot
    ) -> TCPIPStackAuditReport {
        let delta = delta(from: baseline, to: current)
        let ipMeasured =
            baseline.ip["total packets received"] != nil
            && current.ip["total packets received"] != nil
        let ip6Measured =
            baseline.ip6["total packets received"] != nil
            && current.ip6["total packets received"] != nil
        let udpReceivedCandidates = ["datagram(s) received", "datagrams received"]
        let udpMeasured =
            matchedKey(in: baseline.udp, candidates: udpReceivedCandidates, contains: nil) != nil
            && matchedKey(in: current.udp, candidates: udpReceivedCandidates, contains: nil) != nil
        let icmp6Measured = !baseline.icmp6.isEmpty && !current.icmp6.isEmpty
        let anyMeasured =
            ipMeasured || ip6Measured || udpMeasured || icmp6Measured
            || (current.interface != nil && baseline.interface != nil)
            || (current.mbuf != nil && baseline.mbuf != nil)

        var findings: [TCPIPStackFinding] = []
        if !anyMeasured {
            findings.append(
                TCPIPStackFinding(
                    kind: .unavailable,
                    text: String(
                        localized:
                            "Counters could not be read. No conclusion about the network stack can be drawn."
                    )))
        } else {
            let seconds = String(format: "%.0f", max(0, current.capturedAt.timeIntervalSince(baseline.capturedAt)))
            findings.append(
                TCPIPStackFinding(
                    kind: .summary,
                    text: String(
                        format: String(
                            localized:
                                "Over %@ s: %lld IPv4 packets in, %lld IPv4 packets out, %lld IPv6 packets in, %lld UDP datagrams in, %lld UDP datagrams out."
                        ), seconds, delta.ipReceived, delta.ipSent, delta.ip6Received, delta.udpReceived,
                        delta.udpSent)))
        }

        findings.append(TCPIPStackFinding(kind: .tcpUnavailable, text: tcpUnavailableText))

        if delta.counterResets > 0 {
            findings.append(
                TCPIPStackFinding(
                    kind: .counterReset,
                    text: String(
                        format: String(
                            localized:
                                "Some counters decreased during the window and were treated as reset; their deltas are excluded."
                        ))))
        }

        var warnings = 0
        func warn(_ kind: TCPIPStackFinding.Kind, _ text: String) {
            findings.append(TCPIPStackFinding(kind: kind, text: text))
            warnings += 1
        }

        if delta.ipBadHeaderChecksums > 0 {
            warn(
                .checksum,
                String(
                    format: String(
                        localized:
                            "Host-wide IPv4 bad header checksums increased by %lld. This can point to corruption or a malformed sender; checksum offload can also affect this counter."
                    ), delta.ipBadHeaderChecksums))
        }
        if delta.ipOutputDrops > 0 {
            warn(
                .outputDrop,
                String(
                    format: String(
                        localized:
                            "Host-wide IPv4 output packets dropped for lack of buffers increased by %lld."
                    ), delta.ipOutputDrops))
        }
        if delta.ipNoRoute > 0 {
            warn(
                .outputDrop,
                String(
                    format: String(
                        localized:
                            "Host-wide IPv4 output packets discarded because of no route increased by %lld."
                    ), delta.ipNoRoute))
        }
        if delta.ip6BadHeaderChecksums > 0 {
            warn(
                .checksum,
                String(
                    format: String(
                        localized: "Host-wide IPv6 bad header checksums increased by %lld."),
                    delta.ip6BadHeaderChecksums))
        }
        if delta.udpBadChecksum > 0 {
            warn(
                .udpIssue,
                String(
                    format: String(
                        localized: "Host-wide UDP datagrams with bad checksum increased by %lld."),
                    delta.udpBadChecksum))
        }
        if delta.udpNoSocket > 0 {
            warn(
                .udpIssue,
                String(
                    format: String(
                        localized:
                            "Host-wide UDP datagrams dropped because no socket was listening increased by %lld. This often means an app is not listening."
                    ), delta.udpNoSocket))
        }
        if delta.udpFullBuffer > 0 {
            warn(
                .udpIssue,
                String(
                    format: String(
                        localized:
                            "Host-wide UDP datagrams dropped because socket buffers were full increased by %lld."
                    ), delta.udpFullBuffer))
        }
        if delta.icmp6BadChecksum > 0 {
            warn(
                .icmp6Error,
                String(
                    format: String(
                        localized: "Host-wide ICMPv6 messages with bad checksum increased by %lld."),
                    delta.icmp6BadChecksum))
        }
        if delta.icmp6RateLimited > 0 {
            findings.append(
                TCPIPStackFinding(
                    kind: .icmp6RateLimit,
                    text: String(
                        format: String(
                            localized:
                                "ICMPv6 rate limiting suppressed %lld error message(s); this is informational, not a fault."
                        ), delta.icmp6RateLimited)))
        }
        let interfaceErrors =
            delta.interfaceInputErrors + delta.interfaceOutputErrors
            + delta.interfaceCollisions + delta.interfaceDrops
        if interfaceErrors > 0 {
            warn(
                .interfaceIssue,
                String(
                    format: String(
                        localized:
                            "Interface %@ during the window: +%lld input errors, +%lld output errors, +%lld collisions, +%lld drops."
                    ), current.interface?.name ?? baseline.interface?.name ?? "?",
                    delta.interfaceInputErrors, delta.interfaceOutputErrors, delta.interfaceCollisions,
                    delta.interfaceDrops))
        }
        if delta.mbufDenied > 0 {
            warn(
                .mbufDenied,
                String(
                    format: String(
                        localized:
                            "The kernel denied %lld network memory requests during the window; mbufs currently in use: %@."
                    ), delta.mbufDenied, delta.mbufInUse.map(String.init) ?? "—"))
        }

        if warnings == 0, anyMeasured {
            findings.append(
                TCPIPStackFinding(
                    kind: .quiet,
                    text: String(
                        localized:
                            "No new host-wide IPv4, IPv6, UDP, ICMPv6, interface or network-memory error counters were observed during the window."
                    )))
        }

        return TCPIPStackAuditReport(
            baselineAt: baseline.capturedAt, currentAt: current.capturedAt,
            interfaceName: current.interface?.name ?? baseline.interface?.name,
            ipMeasured: ipMeasured, ip6Measured: ip6Measured, udpMeasured: udpMeasured,
            icmp6Measured: icmp6Measured, delta: delta, findings: findings)
    }

    static func delta(
        from baseline: TCPIPStackSnapshot, to current: TCPIPStackSnapshot
    ) -> TCPIPStackDelta {
        var resets = 0
        func diff(_ old: UInt64, _ new: UInt64) -> UInt64 {
            if new >= old { return new - old }
            resets += 1
            return 0
        }
        func protocolDelta(
            _ key: String, _ old: [String: UInt64], _ new: [String: UInt64]
        ) -> UInt64 {
            guard let a = old[key], let b = new[key] else { return 0 }
            return diff(a, b)
        }
        func matchedDelta(
            _ candidates: [String], _ old: [String: UInt64], _ new: [String: UInt64],
            contains: [String]? = nil
        ) -> UInt64 {
            guard let key = matchedKey(in: old, candidates: candidates, contains: contains),
                let keyInNew = matchedKey(in: new, candidates: candidates, contains: contains),
                key == keyInNew, let a = old[key], let b = new[keyInNew]
            else { return 0 }
            return diff(a, b)
        }
        let ipReceivedKey = matchedKey(
            in: baseline.ip, candidates: ["total packets received"], contains: nil)
        let ipReceived = protocolDelta(ipReceivedKey ?? "", baseline.ip, current.ip)
        let ipSent = matchedDelta(
            ["packet(s) sent from this host", "packets sent from this host"],
            baseline.ip, current.ip, contains: ["sent from this host"])
        let ipBad = matchedDelta(
            [], baseline.ip, current.ip, contains: ["bad header checksum"])
        let ipDrops = matchedDelta(
            ["output packet(s) dropped due to no bufs, etc."], baseline.ip, current.ip,
            contains: ["dropped due to no buf"])
        let ipNoRoute = matchedDelta(
            ["output packet(s) discarded due to no route"], baseline.ip, current.ip,
            contains: ["no route"])
        let ip6ReceivedKey = matchedKey(
            in: baseline.ip6, candidates: ["total packets received"], contains: nil)
        let ip6Received = protocolDelta(ip6ReceivedKey ?? "", baseline.ip6, current.ip6)
        let ip6Sent = matchedDelta(
            ["packet(s) sent from this host", "packets sent from this host"],
            baseline.ip6, current.ip6, contains: ["sent from this host"])
        let ip6Bad = matchedDelta(
            [], baseline.ip6, current.ip6, contains: ["bad header checksum"])
        let udpReceived = matchedDelta(
            ["datagram(s) received", "datagrams received"], baseline.udp, current.udp)
        let udpSent = matchedDelta(
            ["datagram(s) output", "datagrams output"], baseline.udp, current.udp)
        let udpBad = matchedDelta([], baseline.udp, current.udp, contains: ["bad checksum"])
        let udpNoSocket = matchedDelta(
            [], baseline.udp, current.udp, contains: ["dropped due to no socket"])
        let udpFull = matchedDelta(
            [], baseline.udp, current.udp, contains: ["full socket buffer"])
        let icmp6Bad = matchedDelta(
            [], baseline.icmp6, current.icmp6, contains: ["bad checksum"])
        let icmp6Rate = matchedDelta(
            [], baseline.icmp6, current.icmp6, contains: ["rate limitation"])

        var ifIn = UInt64(0), ifOut = UInt64(0), ifColl = UInt64(0), ifDrops = UInt64(0)
        if let old = baseline.interface, let new = current.interface, old.name == new.name {
            ifIn = diff(old.ierrors, new.ierrors)
            ifOut = diff(old.oerrors, new.oerrors)
            ifColl = diff(old.collisions, new.collisions)
            ifDrops = diff(old.drops, new.drops)
        }
        var mbufDenied = UInt64(0)
        if let old = baseline.mbuf, let new = current.mbuf {
            mbufDenied = diff(old.memoryDenied, new.memoryDenied)
        }
        return TCPIPStackDelta(
            ipReceived: ipReceived, ipSent: ipSent, ipBadHeaderChecksums: ipBad,
            ipOutputDrops: ipDrops, ipNoRoute: ipNoRoute, ip6Received: ip6Received,
            ip6Sent: ip6Sent, ip6BadHeaderChecksums: ip6Bad, udpReceived: udpReceived,
            udpSent: udpSent, udpBadChecksum: udpBad, udpNoSocket: udpNoSocket,
            udpFullBuffer: udpFull, icmp6BadChecksum: icmp6Bad, icmp6RateLimited: icmp6Rate,
            interfaceInputErrors: ifIn, interfaceOutputErrors: ifOut, interfaceCollisions: ifColl,
            interfaceDrops: ifDrops, mbufDenied: mbufDenied,
            mbufInUse: current.mbuf?.mbufsInUse, counterResets: resets)
    }

    private static func matchedKey(
        in values: [String: UInt64], candidates: [String], contains: [String]?
    ) -> String? {
        for candidate in candidates {
            let normalized = NetstatProtocolParser.normalize(candidate)
            if values[normalized] != nil { return normalized }
        }
        guard let contains, !contains.isEmpty else { return nil }
        return values.keys.sorted().first { key in
            contains.allSatisfy { key.contains($0) }
        }
    }
}
