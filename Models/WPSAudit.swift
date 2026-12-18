import Foundation

struct WPSAuditFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case none
        case summary
        case advertised
        case stateNotConfigured
        case pinMethods
        case setupLocked
        case lockNotReported
        case registrarActive
        case malformed
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct WPSAuditReport: Equatable, Sendable {
    let networkCount: Int
    let advertisedCount: Int
    let findings: [WPSAuditFinding]

    var caveat: String {
        String(
            localized:
                "WPS attributes come from the AP's information element and are self-reported, not authenticated. An absent element in one scan does not prove WPS is off. AP Setup Locked is a lock-out mitigation, not disablement."
        )
    }
}

/// Reads WPS attributes already decoded by `InformationElementParser` from the
/// element detail lines kept on `NetworkModel`. No network access is added.
enum WPSAuditAnalyzer {
    struct Attributes: Equatable, Sendable {
        var state: String?
        var locked: Bool?
        var selectedRegistrar: Bool?
        var methods: [String] = []
        var version2: String?
        var malformed = false
    }

    static func report(networks: [NetworkModel]) -> WPSAuditReport {
        var findings: [WPSAuditFinding] = []
        var advertised = 0

        for network in networks {
            guard let attributes = attributes(for: network) else { continue }
            advertised += 1
            let name = network.displayName

            findings.append(
                WPSAuditFinding(
                    kind: .advertised,
                    text: String(
                        format: String(
                            localized:
                                "%@ advertises WPS in its information element. These values are reported by the AP and not authenticated."
                        ),
                        name)))

            if attributes.malformed {
                findings.append(
                    WPSAuditFinding(
                        kind: .malformed,
                        text: String(
                            format: String(
                                localized:
                                    "%@ has truncated or malformed WPS attributes; no conclusions are drawn from them."),
                            name)))
                continue
            }

            if attributes.state == "Not configured" {
                findings.append(
                    WPSAuditFinding(
                        kind: .stateNotConfigured,
                        text: String(
                            format: String(
                                localized:
                                    "%@ reports WPS state Not configured. Factory-fresh APs can report this; verify the router settings if unexpected."
                            ),
                            name)))
            }

            let pinMethods = attributes.methods.filter { $0 == "Label" || $0 == "Display" || $0 == "Keypad" }
            if !pinMethods.isEmpty {
                findings.append(
                    WPSAuditFinding(
                        kind: .pinMethods,
                        text: String(
                            format: String(
                                localized:
                                    "%@ advertises device-password (PIN) setup methods: %@. Whether the AP rate-limits PIN attempts cannot be determined from the IE."
                            ),
                            name, pinMethods.joined(separator: ", "))))
            }

            if attributes.locked == true {
                findings.append(
                    WPSAuditFinding(
                        kind: .setupLocked,
                        text: String(
                            format: String(
                                localized:
                                    "%@ reports AP Setup Locked. This is a lock-out mitigation, not disablement; adding enrollee devices can still work."
                            ),
                            name)))
            } else if attributes.locked == false, !pinMethods.isEmpty {
                findings.append(
                    WPSAuditFinding(
                        kind: .lockNotReported,
                        text: String(
                            format: String(
                                localized:
                                    "%@ advertises PIN methods and does not report AP Setup Locked right now. Check the router's WPS settings if this network matters to you."
                            ),
                            name)))
            }

            if attributes.selectedRegistrar == true {
                findings.append(
                    WPSAuditFinding(
                        kind: .registrarActive,
                        text: String(
                            format: String(
                                localized:
                                    "%@ reports Selected Registrar at capture time. This is a transient window, not a permanent configuration."
                            ),
                            name)))
            }
        }

        if advertised == 0 {
            findings.append(
                WPSAuditFinding(
                    kind: .none,
                    text: String(
                        localized:
                            "No WPS element was seen in this scan. This does not prove WPS is off; a scan can miss beacons."
                    )))
        } else {
            findings.insert(
                WPSAuditFinding(
                    kind: .summary,
                    text: String(
                        format: String(localized: "%lld of %lld networks advertise WPS."),
                        advertised, networks.count)),
                at: 0)
        }

        return WPSAuditReport(
            networkCount: networks.count, advertisedCount: advertised, findings: findings)
    }

    static func attributes(for network: NetworkModel) -> Attributes? {
        guard
            let element = network.informationElements.first(where: {
                $0.elementId == 221 && $0.detailLines.contains { $0.contains("Wi-Fi Protected Setup (WPS)") }
            })
        else { return nil }
        var attributes = Attributes()
        attributes.malformed = element.detailLines.contains { $0.contains("malformed") }
        for line in element.detailLines {
            if line.hasPrefix("WPS State: ") {
                attributes.state = String(line.dropFirst("WPS State: ".count))
            } else if line.hasPrefix("AP Setup Locked: ") {
                attributes.locked = line.hasSuffix("yes")
            } else if line.hasPrefix("Selected Registrar: ") {
                attributes.selectedRegistrar = line.hasSuffix("yes")
            } else if line.hasPrefix("Methods: ") {
                attributes.methods = String(line.dropFirst("Methods: ".count))
                    .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            } else if line.hasPrefix("WPS Version2: ") {
                attributes.version2 = String(line.dropFirst("WPS Version2: ".count))
            }
        }
        return attributes
    }
}
