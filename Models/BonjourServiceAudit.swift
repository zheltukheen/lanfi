import Foundation

struct BonjourServiceObservation: Identifiable, Equatable, Sendable {
    let name: String
    let type: String
    let domain: String?
    let interfaces: [String]
    let txt: [String: String]

    var id: String { "\(type)|\(name)|\(domain ?? "")" }

    var interfaceLabel: String {
        interfaces.isEmpty ? String(localized: "unknown interface") : interfaces.joined(separator: ", ")
    }

    var txtPreview: String {
        guard !txt.isEmpty else { return "" }
        return txt.sorted { $0.key < $1.key }.prefix(6).map { "\($0.key)=\($0.value)" }
            .joined(separator: " · ")
    }
}

struct BonjourServiceFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case observed
        case empty
        case remoteAccess
        case fileSharing
        case printing
        case media
        case webInterface
        case permissionDenied
        case unavailable
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct BonjourServiceAuditReport: Equatable, Sendable {
    let generatedAt: Date
    let duration: TimeInterval
    let services: [BonjourServiceObservation]
    let findings: [BonjourServiceFinding]

    var typesObserved: Int { Set(services.map(\.type)).count }

    var caveat: String {
        String(
            localized:
                "Bonjour discovery is active: it sends multicast queries visible on the local network. Names and TXT records are self-reported and unauthenticated; discovery does not prove reachability, and this list can include services advertised by this Mac itself."
        )
    }
}

enum BonjourServiceCatalog {
    /// Must stay in sync with `NSBonjourServices` in Info.plist. Only these
    /// types are browsed, so macOS does not reject the query as undeclared.
    static let types: [String] = [
        "_http._tcp",
        "_https._tcp",
        "_ssh._tcp",
        "_sftp-ssh._tcp",
        "_smb._tcp",
        "_afpovertcp._tcp",
        "_airplay._tcp",
        "_raop._tcp",
        "_googlecast._tcp",
        "_spotify-connect._tcp",
        "_sonos._tcp",
        "_ipp._tcp",
        "_ipps._tcp",
        "_printer._tcp",
        "_pdl-datastream._tcp",
        "_workstation._tcp",
        "_device-info._tcp",
        "_hap._tcp",
        "_matter._tcp",
        "_companion-link._tcp",
        "_sleep-proxy._udp",
    ]
}

/// Turns observed Bonjour advertisements into plain observations. It does not
/// call a service insecure, reachable or vulnerable from its type or TXT alone.
enum BonjourServiceAuditAnalyzer {
    enum Status: Equatable, Sendable {
        case ok
        case policyDenied
        case failed(String)
    }

    static func report(
        services: [BonjourServiceObservation],
        duration: TimeInterval,
        status: Status = .ok,
        at now: Date = Date()
    ) -> BonjourServiceAuditReport {
        var findings: [BonjourServiceFinding] = []

        switch status {
        case .policyDenied:
            findings.append(
                BonjourServiceFinding(
                    kind: .permissionDenied,
                    text: String(
                        localized:
                            "macOS denied local network access for Bonjour browsing (PolicyDenied). Allow LanFi in System Settings → Privacy & Security → Local Network, then check again."
                    )))
            return BonjourServiceAuditReport(
                generatedAt: now, duration: duration, services: [], findings: findings)
        case .failed(let message):
            findings.append(
                BonjourServiceFinding(
                    kind: .unavailable,
                    text: String(
                        format: String(
                            localized:
                                "Bonjour browsing could not start (%@). No conclusion about local services can be drawn."
                        ), message)))
            return BonjourServiceAuditReport(
                generatedAt: now, duration: duration, services: [], findings: findings)
        case .ok:
            break
        }

        guard !services.isEmpty else {
            findings.append(
                BonjourServiceFinding(
                    kind: .empty,
                    text: String(
                        localized:
                            "No Bonjour services were observed during the browse window. Devices may be asleep, isolated, or not advertise these types; this is not a clean-network verdict."
                    )))
            return BonjourServiceAuditReport(
                generatedAt: now, duration: duration, services: services, findings: findings)
        }

        findings.append(
            BonjourServiceFinding(
                kind: .observed,
                text: String(
                    format: String(
                        localized: "Observed %lld service instances across %lld types."),
                    services.count, Set(services.map(\.type)).count)))

        let remoteTypes: Set<String> = ["_ssh._tcp", "_sftp-ssh._tcp", "_workstation._tcp"]
        let fileTypes: Set<String> = ["_smb._tcp", "_afpovertcp._tcp"]
        let printTypes: Set<String> = ["_ipp._tcp", "_ipps._tcp", "_printer._tcp", "_pdl-datastream._tcp"]
        let mediaTypes: Set<String> = [
            "_airplay._tcp", "_raop._tcp", "_googlecast._tcp", "_spotify-connect._tcp",
            "_sonos._tcp",
        ]
        let webTypes: Set<String> = ["_http._tcp", "_https._tcp"]

        appendCategory(
            .remoteAccess, types: remoteTypes, services: services,
            format: String(
                localized:
                    "Remote access service advertised: %@. Discovery does not imply reachability or weak configuration."
            ),
            to: &findings)
        appendCategory(
            .fileSharing, types: fileTypes, services: services,
            format: String(localized: "File sharing service advertised: %@."), to: &findings)
        appendCategory(
            .printing, types: printTypes, services: services,
            format: String(localized: "Printer service advertised: %@."), to: &findings)
        appendCategory(
            .media, types: mediaTypes, services: services,
            format: String(localized: "Media service advertised: %@."), to: &findings)
        appendCategory(
            .webInterface, types: webTypes, services: services,
            format: String(
                localized:
                    "Web interface advertised: %@. The type does not prove whether the page uses HTTPS or needs a login."
            ),
            to: &findings)

        return BonjourServiceAuditReport(
            generatedAt: now, duration: duration, services: services, findings: findings)
    }

    private static func appendCategory(
        _ kind: BonjourServiceFinding.Kind,
        types: Set<String>,
        services: [BonjourServiceObservation],
        format: String,
        to findings: inout [BonjourServiceFinding]
    ) {
        let matching = services.filter { types.contains($0.type) }
        guard !matching.isEmpty else { return }
        let labels = Array(
            Set(
                matching.map {
                    "\($0.type) (\($0.name))"
                }
            )
        ).sorted()
        let shown = labels.prefix(6).joined(separator: ", ")
        let suffix =
            labels.count > 6
            ? " " + String(format: String(localized: "and %lld more"), labels.count - 6) : ""
        findings.append(
            BonjourServiceFinding(
                kind: kind,
                text: String(format: format, shown + suffix)))
    }
}
