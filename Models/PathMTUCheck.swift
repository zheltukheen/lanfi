import Foundation

struct PathMTUEnvironment: Equatable, Sendable {
    let targetHost: String
    let targetIPv4: String?
    let interfaceName: String?
    let localMTU: Int?

    var isTunnel: Bool {
        guard let name = interfaceName?.lowercased() else { return false }
        return name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec")
            || name.hasPrefix("gif")
    }
}

enum PathMTUProbeKind: String, Equatable, Sendable {
    case reply
    case fragmentationNeeded
    case messageTooLong
    case noReply
    case toolFailure
}

struct PathMTUProbeResult: Equatable, Sendable {
    /// Total IPv4 packet size, including the 20-byte header and 8-byte ICMP header.
    let packetSize: Int
    let payloadSize: Int
    let kind: PathMTUProbeKind
    let routerMTU: Int?
    let detail: String?
}

struct PathMTUFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case unreachable
        case lowerBound
        case bracketed
        case routerCeiling
        case silentDrop
        case localLimit
        case tunnelCaveat
        case unknown
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct PathMTUReport: Equatable, Sendable {
    let testedAt: Date
    let environment: PathMTUEnvironment
    let probes: [PathMTUProbeResult]
    let findings: [PathMTUFinding]

    var caveat: String {
        String(
            localized:
                "TCP is not checked. MSS is negotiated from each end's own interface MTU and does not prove the path MTU."
        )
    }
}

/// Builds a bounded DF probe plan and turns the replies into lower bounds or
/// brackets. An unanswered probe without an ICMP error is unknown, not proof of
/// a black hole, and a local "Message too long" is not a path measurement.
enum PathMTUAnalyzer {
    static let minimumIPv4MTU = 576
    static let standardMTU = 1500

    static func probePlan(localMTU: Int?) -> [Int] {
        let cap = min(max(localMTU ?? standardMTU, minimumIPv4MTU), standardMTU)
        guard let localMTU, localMTU < minimumIPv4MTU else {
            let ladder = [cap, 1492, 1476, 1452, 1400, 1300, 1220, 1000, 800, 576]
            return Array(Set(ladder.filter { $0 <= cap })).sorted(by: >)
        }
        return []
    }

    static func evaluate(
        environment: PathMTUEnvironment,
        probes: [PathMTUProbeResult],
        at now: Date = Date()
    ) -> PathMTUReport {
        var findings: [PathMTUFinding] = []

        guard environment.targetIPv4 != nil else {
            findings.append(
                PathMTUFinding(
                    kind: .unknown,
                    text: String(
                        localized:
                            "The target name did not resolve to an IPv4 address. The path MTU was not tested."
                    )))
            return PathMTUReport(
                testedAt: now, environment: environment, probes: probes, findings: findings)
        }

        guard !probes.isEmpty else {
            findings.append(
                PathMTUFinding(
                    kind: .unknown,
                    text: String(
                        localized:
                            "No MTU probe could be sent for this target. The path MTU was not tested.")))
            return PathMTUReport(
                testedAt: now, environment: environment, probes: probes, findings: findings)
        }

        let successes = probes.filter { $0.kind == .reply }
        let toolFailures = probes.filter { $0.kind == .toolFailure }
        if successes.isEmpty, !toolFailures.isEmpty {
            findings.append(
                PathMTUFinding(
                    kind: .unknown,
                    text: String(
                        localized:
                            "The MTU probe could not run. No conclusion about the network can be drawn."
                    )))
            return PathMTUReport(
                testedAt: now, environment: environment, probes: probes, findings: findings)
        }

        if let local = probes.filter({ $0.kind == .messageTooLong }).map(\.packetSize).max() {
            findings.append(
                PathMTUFinding(
                    kind: .localLimit,
                    text: String(
                        format: String(
                            localized:
                                "The system refused to send a %lld-byte probe (Message too long). That is a local or cached limit, not a path measurement."
                        ), local)))
        }

        guard let largestSuccess = successes.map(\.packetSize).max() else {
            let ceilings = probes.compactMap(\.routerMTU)
            if let ceiling = ceilings.min() {
                findings.append(
                    PathMTUFinding(
                        kind: .routerCeiling,
                        text: String(
                            format: String(
                                localized:
                                    "A router on the path reported a needed MTU of %lld bytes."),
                            ceiling)))
            }
            findings.append(
                PathMTUFinding(
                    kind: .unreachable,
                    text: String(
                        localized:
                            "No unfragmented probe received a reply. The host or path may drop ICMP, so the path MTU is unknown."
                    )))
            return PathMTUReport(
                testedAt: now, environment: environment, probes: probes, findings: findings)
        }

        let failedAbove = probes.filter { $0.packetSize > largestSuccess }
            .sorted { $0.packetSize < $1.packetSize }
        let ceiling = failedAbove.compactMap(\.routerMTU).min()

        if let ceiling {
            findings.append(
                PathMTUFinding(
                    kind: .routerCeiling,
                    text: String(
                        format: String(
                            localized:
                                "A router on the path reported a needed MTU of %lld bytes for %lld-byte probes."
                        ), ceiling, failedAbove.first?.packetSize ?? largestSuccess)))
        }

        if let firstFailure = failedAbove.first {
            let upper = max(
                min(firstFailure.packetSize, ceiling ?? firstFailure.packetSize), largestSuccess)
            if upper > largestSuccess {
                findings.append(
                    PathMTUFinding(
                        kind: .bracketed,
                        text: String(
                            format: String(
                                localized:
                                    "Largest unfragmented probe that completed: %lld bytes. %lld-byte probes did not complete, so the path MTU is between %lld and %lld bytes."
                            ), largestSuccess, firstFailure.packetSize, largestSuccess, upper)))
            } else {
                findings.append(
                    PathMTUFinding(
                        kind: .lowerBound,
                        text: String(
                            format: String(
                                localized:
                                    "Packets of %lld bytes completed the round trip without fragmentation. The path MTU is at least %lld bytes."
                            ), largestSuccess, largestSuccess)))
            }
            if firstFailure.kind == .noReply {
                findings.append(
                    PathMTUFinding(
                        kind: .silentDrop,
                        text: String(
                            format: String(
                                localized:
                                    "A %lld-byte probe got no reply and no fragmentation-needed message. This can be a path MTU black hole or ICMP filtering; the test cannot tell which."
                            ), firstFailure.packetSize)))
            }
        } else {
            findings.append(
                PathMTUFinding(
                    kind: .lowerBound,
                    text: String(
                        format: String(
                            localized:
                                "Packets of %lld bytes completed the round trip without fragmentation. The path MTU is at least %lld bytes."
                        ), largestSuccess, largestSuccess)))
        }

        if environment.isTunnel, let name = environment.interfaceName,
            let localMTU = environment.localMTU
        {
            findings.append(
                PathMTUFinding(
                    kind: .tunnelCaveat,
                    text: String(
                        format: String(
                            localized:
                                "Probes left through %@ (local MTU %lld, a tunnel interface). The result describes the usable size inside the tunnel, not the underlying link MTU."
                        ), name, localMTU)))
        }

        return PathMTUReport(
            testedAt: now, environment: environment, probes: probes, findings: findings)
    }
}
