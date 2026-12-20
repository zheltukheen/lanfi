import Foundation

struct LinkPortInfo: Identifiable, Equatable, Sendable {
    let id: String
    let portName: String
    let device: String
}

enum LinkHardwarePortsParser {
    static func parse(_ text: String) -> [LinkPortInfo] {
        var result: [LinkPortInfo] = []
        var portName: String?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line == "VLAN Configurations" || line.allSatisfy({ $0 == "=" }) { break }
            if line.hasPrefix("Hardware Port:") {
                portName = line.dropFirst("Hardware Port:".count).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Device:"), let port = portName {
                let device = line.dropFirst("Device:".count).trimmingCharacters(in: .whitespaces)
                if device.hasPrefix("en") {
                    result.append(LinkPortInfo(id: device, portName: port, device: device))
                }
                portName = nil
            }
        }
        return result
    }
}

struct LinkPortSnapshot: Equatable, Sendable {
    let portName: String
    let device: String
    let mtu: Int?
    let statusActive: Bool?
    let mediaCurrent: String?
    let mediaActive: String?
    let activeMTU: Int?
    let configuredMTU: Int?
    let supportedSpeeds: [Int]

    var isWiFi: Bool {
        let lower = portName.lowercased()
        return lower.contains("wi-fi") || lower.contains("airport")
    }

    var activeSpeedMbps: Int? { MediaParser.activeSpeedMbps(mediaActive) }
    var isHalfDuplex: Bool { MediaParser.isHalfDuplex(mediaActive) }
    var gigabitCapable: Bool { (supportedSpeeds.max() ?? 0) >= 1000 }
    var isForcedMedia: Bool {
        guard let current = mediaCurrent?.lowercased() else { return false }
        return !current.hasPrefix("autoselect")
    }
}

struct LinkMediaFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case noActivePort
        case wifiLink
        case slowLink
        case halfDuplex
        case forcedMediaMismatch
        case mtuDrift
        case tunnelMTU
        case noWiFi
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct LinkMediaReport: Equatable, Sendable {
    let generatedAt: Date
    let defaultInterface: String?
    let ports: [LinkPortSnapshot]
    let tunnelMTUs: [(name: String, mtu: Int)]
    let findings: [LinkMediaFinding]

    static func == (lhs: LinkMediaReport, rhs: LinkMediaReport) -> Bool {
        lhs.generatedAt == rhs.generatedAt && lhs.defaultInterface == rhs.defaultInterface
            && lhs.ports == rhs.ports && lhs.findings == rhs.findings
            && lhs.tunnelMTUs.map(\.name) == rhs.tunnelMTUs.map(\.name)
            && lhs.tunnelMTUs.map(\.mtu) == rhs.tunnelMTUs.map(\.mtu)
    }

    var activePortCount: Int { ports.filter { $0.statusActive == true }.count }
    var parentMTU: Int? {
        if let active = ports.first(where: { $0.statusActive == true }) { return active.mtu }
        return ports.compactMap(\.mtu).first
    }

    var caveat: String {
        String(
            localized:
                "Reads ifconfig, networksetup media and MTU settings and the default route. Speed and duplex are not reported for Wi-Fi, and the switch's own capabilities are not visible from this Mac."
        )
    }
}

enum LinkMediaAnalyzer {
    static func report(
        defaultInterface: String?,
        ports: [LinkPortSnapshot],
        wanMTUs: [String: Int]? = nil,
        at now: Date = Date()
    ) -> LinkMediaReport {
        var findings: [LinkMediaFinding] = []

        // Only utun interfaces belong in the tunnel list.
        let tunnels =
            (wanMTUs ?? [:]).filter { $0.key.hasPrefix("utun") }
            .map { (name: $0.key, mtu: $0.value) }
            .sorted { $0.name < $1.name }
        let active = ports.filter { $0.statusActive == true }
        let parentMTU = active.compactMap(\.mtu).first ?? ports.compactMap(\.mtu).first

        let summary = String(
            format: String(
                localized:
                    "Active hardware ports: %d of %d. Default interface: %@. Tunnels with MTU: %d."),
            active.count, ports.count, defaultInterface ?? String(localized: "not determined"),
            tunnels.count)
        findings.append(LinkMediaFinding(kind: .summary, text: summary))

        if active.isEmpty {
            findings.append(
                LinkMediaFinding(
                    kind: .noActivePort,
                    text: String(
                        localized:
                            "No physical hardware port reports an active link. An Ethernet cable may be unplugged and Wi-Fi may be off."
                    )))
        }

        for port in active {
            if port.isWiFi {
                let mtuText = port.mtu.map(String.init) ?? String(localized: "not determined")
                findings.append(
                    LinkMediaFinding(
                        kind: .wifiLink,
                        text: String(
                            format: String(
                                localized:
                                    "Wi-Fi (%@) is active with MTU %@. networksetup does not report speed or duplex for Wi-Fi."
                            ), port.device, mtuText)))
            } else {
                let activeSpeed = port.activeSpeedMbps
                if port.gigabitCapable, let speed = activeSpeed, speed < 1000 {
                    let activeText = port.mediaActive ?? "\(speed)"
                    let maxText = "\(port.supportedSpeeds.max() ?? 0)"
                    findings.append(
                        LinkMediaFinding(
                            kind: .slowLink,
                            text: String(
                                format: String(
                                    localized:
                                        "Ethernet link on %@ is active at %@, while the adapter supports up to %@baseT. A slower link can come from the cable, switch port or a forced setting."
                                ), port.device, activeText, maxText)))
                }
                if port.isHalfDuplex {
                    findings.append(
                        LinkMediaFinding(
                            kind: .halfDuplex,
                            text: String(
                                format: String(
                                    localized:
                                        "Ethernet link on %@ is running half-duplex (%@). Half-duplex usually means a negotiation problem or a forced setting."
                                ), port.device, port.mediaActive ?? "")))
                }
                if port.isForcedMedia, let current = port.mediaCurrent,
                    let activeMedia = port.mediaActive,
                    normalize(current) != normalize(activeMedia)
                {
                    findings.append(
                        LinkMediaFinding(
                            kind: .forcedMediaMismatch,
                            text: String(
                                format: String(
                                    localized:
                                        "Media on %@ is set to %@ while the active media is %@. A forced setting can keep the link below its best speed."
                                ), port.device, current, activeMedia)))
                }
            }

            if let activeMTU = port.activeMTU, let configuredMTU = port.configuredMTU,
                activeMTU != configuredMTU || configuredMTU != 1500
            {
                findings.append(
                    LinkMediaFinding(
                        kind: .mtuDrift,
                        text: String(
                            format: String(
                                localized:
                                    "MTU on %@: active %d, configured %d. The usual Ethernet MTU is 1500; a different value may be intentional for a special network."
                            ), port.device, activeMTU, configuredMTU)))
            }
        }

        if let parentMTU, parentMTU > 0 {
            for tunnel in tunnels where tunnel.mtu + 60 > parentMTU {
                findings.append(
                    LinkMediaFinding(
                        kind: .tunnelMTU,
                        text: String(
                            format: String(
                                localized:
                                    "Tunnel %@ has MTU %d against a parent MTU of %d. Encapsulation adds headers, so large packets may stall; a lower tunnel MTU is often safer."
                            ), tunnel.name, tunnel.mtu, parentMTU)))
            }
        }

        return LinkMediaReport(
            generatedAt: now, defaultInterface: defaultInterface, ports: ports,
            tunnelMTUs: tunnels, findings: findings)
    }

    private static func normalize(_ media: String) -> String {
        media.lowercased().split(whereSeparator: { $0 == " " || $0 == "<" || $0 == ">" }).joined(
            separator: " ")
    }
}
