import Foundation

struct HardwarePortInfo: Identifiable, Equatable, Sendable {
    let id: String
    let portName: String
    let device: String

    var isWiFi: Bool { portName.lowercased().contains("wi-fi") || portName.lowercased().contains("airport") }
    var isEthernet: Bool {
        let lower = portName.lowercased()
        return lower.contains("ethernet") || lower.contains("lan") || lower.contains("thunderbolt")
    }
}

enum HardwarePortsParser {
    /// Parses `networksetup -listallhardwareports` blocks.
    static func parse(_ text: String) -> [HardwarePortInfo] {
        var result: [HardwarePortInfo] = []
        var portName: String?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line == "VLAN Configurations" || line.allSatisfy({ $0 == "=" }) { break }
            if line.hasPrefix("Hardware Port:") {
                portName = line.dropFirst("Hardware Port:".count).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Device:"), let port = portName {
                let device = line.dropFirst("Device:".count).trimmingCharacters(in: .whitespaces)
                if !device.isEmpty {
                    result.append(HardwarePortInfo(id: device, portName: port, device: device))
                }
                portName = nil
            }
        }
        return result
    }
}

struct InterfaceSnapshot: Equatable, Sendable {
    let name: String
    let mtu: Int?
    let isRunning: Bool
    let statusActive: Bool?
    let ether: String?
}

enum IfconfigParser {
    /// Parses `ifconfig -a` into one snapshot per interface.
    static func parseAll(_ text: String) -> [InterfaceSnapshot] {
        var result: [InterfaceSnapshot] = []
        var name: String?
        var mtu: Int?
        var isRunning = false
        var statusActive: Bool?
        var ether: String?

        func flush() {
            guard let name else { return }
            result.append(
                InterfaceSnapshot(
                    name: name, mtu: mtu, isRunning: isRunning, statusActive: statusActive,
                    ether: ether))
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if !line.hasPrefix(" ") && !line.hasPrefix("\t"), let colon = line.firstIndex(of: ":") {
                flush()
                name = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                mtu = nil
                isRunning = false
                statusActive = nil
                ether = nil
                let header = String(line[colon...])
                if let capture = firstCapture(in: header, pattern: #"mtu (\d+)"#) {
                    mtu = Int(capture)
                }
                if let flags = firstCapture(in: header, pattern: #"<([^>]*)>"#) {
                    isRunning = flags.split(separator: ",").contains {
                        $0.trimmingCharacters(in: .whitespaces) == "RUNNING"
                    }
                }
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("ether ") {
                ether = trimmed.split(separator: " ").dropFirst().first.map(String.init)
            } else if trimmed.hasPrefix("status:") {
                let value = trimmed.dropFirst("status:".count).trimmingCharacters(in: .whitespaces)
                statusActive = value.lowercased() == "active"
            }
        }
        flush()
        return result
    }

    static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
            match.numberOfRanges > 1,
            let capture = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[capture])
    }
}

enum MediaParser {
    /// Accepts `1000baseT`, `2500Base-T`, `10GBASE-T` and similar tokens.
    static func speedMbps(_ token: String) -> Int? {
        let lower = token.lowercased()
        if lower.hasPrefix("10gbase") { return 10000 }
        if lower.hasPrefix("5gbase") { return 5000 }
        if lower.hasPrefix("2.5gbase") { return 2500 }
        if lower.hasPrefix("2500base") { return 2500 }
        if lower.hasPrefix("1000base") { return 1000 }
        if lower.hasPrefix("100base") { return 100 }
        if lower.hasPrefix("10base") { return 10 }
        return nil
    }

    /// Parses `networksetup -getMedia <device>`.
    static func parseNetworkSetup(_ text: String) -> (current: String?, active: String?) {
        var current: String?
        var active: String?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Current:") {
                current = line.dropFirst("Current:".count).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Active:") {
                active = line.dropFirst("Active:".count).trimmingCharacters(in: .whitespaces)
            }
        }
        return (current?.isEmpty == true ? nil : current, active?.isEmpty == true ? nil : active)
    }

    static func activeSpeedMbps(_ active: String?) -> Int? {
        guard let active else { return nil }
        let lower = active.lowercased()
        if lower.hasPrefix("autoselect") || lower == "none" { return nil }
        let token = lower.split(whereSeparator: { $0 == " " || $0 == "<" }).first.map(String.init) ?? ""
        return speedMbps(token)
    }

    static func isHalfDuplex(_ active: String?) -> Bool {
        guard let active else { return false }
        let lower = active.lowercased()
        return lower.contains("half-duplex") && !lower.contains("full-duplex")
    }

    /// Parses supported speeds from `ifconfig -m <device>`.
    static func supportedSpeeds(_ text: String) -> [Int] {
        var inSupported = false
        var speeds: Set<Int> = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed == "supported media:" {
                inSupported = true
                continue
            }
            if inSupported {
                guard trimmed.hasPrefix("media ") else { break }
                let token = trimmed.dropFirst("media ".count).split(separator: " ").first.map(String.init) ?? ""
                if let speed = speedMbps(token) { speeds.insert(speed) }
            }
        }
        return speeds.sorted()
    }
}

enum NetworkSetupMTUParser {
    /// Parses `Active MTU: 1500 (Current Setting: 1500)`.
    static func parse(_ text: String) -> (active: Int?, current: Int?) {
        let active = IfconfigParser.firstCapture(in: text, pattern: #"Active MTU:\s*(\d+)"#).flatMap(Int.init)
        let current = IfconfigParser.firstCapture(in: text, pattern: #"Current Setting:\s*(\d+)"#).flatMap(Int.init)
        return (active, current)
    }
}

enum DefaultRouteParser {
    static func interface(_ text: String) -> String? {
        IfconfigParser.firstCapture(in: text, pattern: #"interface:\s*(\S+)"#)
    }
}

enum AddressInspector {
    static func normalizedMAC(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let regex = try? NSRegularExpression(
                pattern: #"[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}"#)
        else { return nil }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        guard let match = regex.firstMatch(in: trimmed, range: range),
            let capture = Range(match.range, in: trimmed)
        else { return nil }
        return String(trimmed[capture]).lowercased()
    }

    /// True when the first octet has the locally administered bit set and the
    /// multicast bit clear.
    static func isLocallyAdministered(_ mac: String) -> Bool {
        guard let first = mac.split(separator: ":").first,
            let octet = UInt8(first, radix: 16)
        else { return false }
        return (octet & 0x02) != 0 && (octet & 0x01) == 0
    }

    static func isMasked(_ mac: String) -> Bool {
        mac == "02:00:00:00:00:00" || mac == "00:00:00:00:00:00"
    }
}

enum PrivateWiFiVerdict: String, Equatable, Sendable {
    case privateAddress
    case unexpectedAddress
    case hardwareAddress
    case masked
    case noAddress
    case noWiFi
    case notDetermined

    var label: String {
        switch self {
        case .privateAddress: return String(localized: "Private address in use")
        case .unexpectedAddress: return String(localized: "Address differs")
        case .hardwareAddress: return String(localized: "Hardware address")
        case .masked: return String(localized: "Masked")
        case .noAddress: return String(localized: "No Wi-Fi address")
        case .noWiFi: return String(localized: "No Wi-Fi port")
        case .notDetermined: return String(localized: "Not measured")
        }
    }
}

struct PrivateWiFiFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case noWiFi
        case noAddress
        case masked
        case privateAddress
        case unexpectedAddress
        case hardwareAddress
        case hardwareLocallyAdministered
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct PrivateWiFiReport: Equatable, Sendable {
    let generatedAt: Date
    let portName: String?
    let device: String?
    let inUseMAC: String?
    let hardwareMAC: String?
    let verdict: PrivateWiFiVerdict
    let findings: [PrivateWiFiFinding]

    var caveat: String {
        String(
            localized:
                "Compares the Wi-Fi address in use from ifconfig with the hardware address from networksetup. macOS does not let a standard app read whether Private Wi-Fi Address is set to Off, Fixed or Rotating."
        )
    }
}

enum PrivateWiFiAnalyzer {
    static func report(
        port: HardwarePortInfo?,
        inUseMAC: String?,
        hardwareMAC: String?,
        at now: Date = Date()
    ) -> PrivateWiFiReport {
        let inUse = AddressInspector.normalizedMAC(inUseMAC)
        let hardware = AddressInspector.normalizedMAC(hardwareMAC)
        var findings: [PrivateWiFiFinding] = []
        let verdict: PrivateWiFiVerdict
        let portLabel = port?.portName ?? String(localized: "not determined")
        let deviceLabel = port?.device ?? String(localized: "not determined")

        guard let port else {
            verdict = .noWiFi
            findings.append(
                PrivateWiFiFinding(
                    kind: .noWiFi,
                    text: String(
                        localized:
                            "No Wi-Fi hardware port was reported by networksetup. The private address state is not determined."
                    )))
            return PrivateWiFiReport(
                generatedAt: now, portName: nil, device: nil, inUseMAC: nil, hardwareMAC: nil,
                verdict: verdict, findings: findings)
        }

        let summary = String(
            format: String(
                localized:
                    "Wi-Fi port %@ (%@). Address in use: %@. Hardware address: %@."),
            portLabel, deviceLabel, inUse ?? String(localized: "not determined"),
            hardware ?? String(localized: "not determined"))
        findings.append(PrivateWiFiFinding(kind: .summary, text: summary))

        if let inUse, AddressInspector.isMasked(inUse) {
            verdict = .masked
            findings.append(
                PrivateWiFiFinding(
                    kind: .masked,
                    text: String(
                        format: String(
                            localized:
                                "The Wi-Fi address reported to this app is masked (%@), so the comparison is not determined."
                        ), inUse)))
        } else if inUse == nil {
            verdict = .noAddress
            findings.append(
                PrivateWiFiFinding(
                    kind: .noAddress,
                    text: String(
                        localized:
                            "No Wi-Fi address is in use right now; Wi-Fi may be off or not associated. This is not a finding about the Private Wi-Fi Address setting."
                    )))
        } else if let inUse, let hardware, inUse == hardware {
            verdict = .hardwareAddress
            findings.append(
                PrivateWiFiFinding(
                    kind: .hardwareAddress,
                    text: String(
                        format: String(
                            localized:
                                "Wi-Fi is using this Mac's hardware address (%@) right now. Private Wi-Fi Address does not appear to be in effect for the current network."
                        ), inUse)))
        } else if let inUse, let hardware, inUse != hardware {
            if AddressInspector.isLocallyAdministered(inUse) {
                verdict = .privateAddress
                findings.append(
                    PrivateWiFiFinding(
                        kind: .privateAddress,
                        text: String(
                            format: String(
                                localized:
                                    "Wi-Fi is using a locally administered address (%@), different from the hardware address (%@). That is what Private Wi-Fi Address looks like from the network; macOS does not expose whether it is Fixed or Rotating to a standard app."
                            ), inUse, hardware)))
            } else {
                verdict = .unexpectedAddress
                findings.append(
                    PrivateWiFiFinding(
                        kind: .unexpectedAddress,
                        text: String(
                            format: String(
                                localized:
                                    "The Wi-Fi address in use (%@) differs from the hardware address (%@) but is not locally administered. This is not the usual Private Wi-Fi Address pattern; a manual or third-party override may be present."
                            ), inUse, hardware)))
            }
        } else {
            verdict = .notDetermined
            findings.append(
                PrivateWiFiFinding(
                    kind: .noAddress,
                    text: String(
                        localized:
                            "The hardware address could not be read, so the comparison is not determined."
                    )))
        }

        if let inUse, let hardware, inUse != hardware,
            AddressInspector.isLocallyAdministered(hardware)
        {
            findings.append(
                PrivateWiFiFinding(
                    kind: .hardwareLocallyAdministered,
                    text: String(
                        localized:
                            "The adapter's hardware address itself is locally administered, so the bit test is not informative here."
                    )))
        }

        return PrivateWiFiReport(
            generatedAt: now, portName: port.portName, device: port.device, inUseMAC: inUse,
            hardwareMAC: hardware, verdict: verdict, findings: findings)
    }
}
