import Foundation

enum AirDropMode: String, Equatable, Sendable {
    case everyone
    case contactsOnly
    case off
    case notSet
    case unknown

    var label: String {
        switch self {
        case .everyone: return String(localized: "Everyone")
        case .contactsOnly: return String(localized: "Contacts Only")
        case .off: return String(localized: "Off")
        case .notSet: return String(localized: "not set")
        case .unknown: return String(localized: "not determined")
        }
    }

    static func parse(_ output: String) -> AirDropMode {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.contains("does not exist") { return .notSet }
        switch trimmed.lowercased() {
        case "everyone": return .everyone
        case "contacts only": return .contactsOnly
        case "off": return .off
        default: return .unknown
        }
    }
}

enum SharingJobState: String, Equatable, Sendable {
    case loaded
    case disabledOverride
    case enabledOverride
    case notLoaded

    var label: String {
        switch self {
        case .loaded: return String(localized: "loaded")
        case .disabledOverride: return String(localized: "disabled in launchd")
        case .enabledOverride: return String(localized: "enabled by override, not loaded")
        case .notLoaded: return String(localized: "not loaded")
        }
    }

    static func parse(printOutput: String, disabledOutput: String, label: String) -> SharingJobState {
        let output = printOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let loaded =
            !output.isEmpty && !output.contains("Could not find service")
            && !output.contains("Bad request") && output.contains("state =")
        if loaded { return .loaded }
        guard let disabled = disabledByOverride(disabledOutput, label: label) else {
            return .notLoaded
        }
        return disabled ? .disabledOverride : .enabledOverride
    }

    /// Reads the `"label" => disabled|enabled|true|false` override line.
    static func disabledByOverride(_ output: String, label: String) -> Bool? {
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.contains("\"\(label)\"") else { continue }
            if line.contains("=> disabled") || line.contains("=> true") { return true }
            if line.contains("=> enabled") || line.contains("=> false") { return false }
        }
        return nil
    }
}

enum IPForwardingParser {
    static func parse(_ text: String) -> Bool? {
        guard
            let regex = try? NSRegularExpression(
                pattern: #"net\.inet\.ip\.forwarding:\s*([01])"#)
        else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
            match.numberOfRanges > 1,
            let capture = Range(match.range(at: 1), in: text)
        else { return nil }
        return text[capture] == "1"
    }
}

enum InternetSharingNATParser {
    /// Reads `"Enabled" => 1` from `plutil -p com.apple.nat`.
    static func parse(_ plutilOutput: String) -> Bool? {
        let trimmed = plutilOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let regex = try? NSRegularExpression(pattern: #"(?:"Enabled"|\bEnabled)\s*=>\s*([01])"#)
        else { return nil }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        guard let match = regex.firstMatch(in: trimmed, range: range),
            match.numberOfRanges > 1,
            let capture = Range(match.range(at: 1), in: trimmed)
        else { return nil }
        return trimmed[capture] == "1"
    }
}

struct SharingExposureFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case screenSharing
        case fileSharing
        case airDrop
        case internetSharingActive
        case forwardingOn
        case noExposure
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct SharingExposureReport: Equatable, Sendable {
    let generatedAt: Date
    let airDrop: AirDropMode
    let screenSharing: SharingJobState
    let fileSharing: SharingJobState
    let ipForwarding: Bool?
    let ipv6Forwarding: Bool?
    let sharingBridgeUp: Bool
    let natEnabled: Bool?
    let findings: [SharingExposureFinding]

    var internetSharingActive: Bool {
        ipForwarding == true && (sharingBridgeUp || natEnabled == true)
    }

    var caveat: String {
        String(
            localized:
                "Reads launchd jobs, user preferences, the NAT configuration file and sysctl. It shows configured services and loaded jobs, not whether a peer actually connected."
        )
    }
}

enum SharingExposureAnalyzer {
    static func report(
        airDrop: AirDropMode,
        screenSharing: SharingJobState,
        fileSharing: SharingJobState,
        ipForwarding: Bool?,
        ipv6Forwarding: Bool? = nil,
        sharingBridgeUp: Bool = false,
        natEnabled: Bool? = nil,
        at now: Date = Date()
    ) -> SharingExposureReport {
        var findings: [SharingExposureFinding] = []
        let forwardingLabel =
            ipForwarding.map { $0 ? String(localized: "on") : String(localized: "off") }
            ?? String(localized: "not determined")
        findings.append(
            SharingExposureFinding(
                kind: .summary,
                text: String(
                    format: String(
                        localized:
                            "Screen Sharing: %@. File Sharing: %@. AirDrop: %@. IP forwarding: %@."),
                    screenSharing.label, fileSharing.label, airDrop.label, forwardingLabel)))

        switch screenSharing {
        case .loaded:
            findings.append(
                SharingExposureFinding(
                    kind: .screenSharing,
                    text: String(
                        localized:
                            "The Screen Sharing launchd job is loaded in the system domain. Remote access to this Mac may be available; check whether you use it."
                    )))
        case .disabledOverride:
            findings.append(
                SharingExposureFinding(
                    kind: .screenSharing,
                    text: String(
                        localized: "Screen Sharing is disabled in launchd and not loaded.")))
        case .enabledOverride:
            findings.append(
                SharingExposureFinding(
                    kind: .screenSharing,
                    text: String(
                        localized:
                            "Screen Sharing has an enabled launchd override but the job is not loaded right now."
                    )))
        case .notLoaded:
            findings.append(
                SharingExposureFinding(
                    kind: .screenSharing,
                    text: String(
                        localized:
                            "Screen Sharing is not loaded in the launchd system domain.")))
        }

        switch fileSharing {
        case .loaded:
            findings.append(
                SharingExposureFinding(
                    kind: .fileSharing,
                    text: String(
                        localized:
                            "The File Sharing (SMB) launchd job is loaded in the system domain. Check share points in System Settings if you do not use it."
                    )))
        case .disabledOverride:
            findings.append(
                SharingExposureFinding(
                    kind: .fileSharing,
                    text: String(
                        localized: "File Sharing (SMB) is disabled in launchd and not loaded.")))
        case .enabledOverride:
            findings.append(
                SharingExposureFinding(
                    kind: .fileSharing,
                    text: String(
                        localized:
                            "File Sharing (SMB) has an enabled launchd override but the job is not loaded right now."
                    )))
        case .notLoaded:
            findings.append(
                SharingExposureFinding(
                    kind: .fileSharing,
                    text: String(
                        localized:
                            "File Sharing (SMB) is not loaded in the launchd system domain.")))
        }

        switch airDrop {
        case .everyone:
            findings.append(
                SharingExposureFinding(
                    kind: .airDrop,
                    text: String(
                        localized:
                            "AirDrop discoverability is set to Everyone. Apple devices nearby can see this Mac; this is a saved preference, not a live scan."
                    )))
        case .contactsOnly:
            findings.append(
                SharingExposureFinding(
                    kind: .airDrop,
                    text: String(
                        localized: "AirDrop discoverability is set to Contacts Only.")))
        case .off:
            findings.append(
                SharingExposureFinding(
                    kind: .airDrop,
                    text: String(localized: "AirDrop discoverability is set to Off.")))
        case .notSet:
            findings.append(
                SharingExposureFinding(
                    kind: .airDrop,
                    text: String(
                        localized:
                            "AirDrop discoverability is not set in user preferences, so the system default applies. This is not a measurement of current visibility."
                    )))
        case .unknown:
            findings.append(
                SharingExposureFinding(
                    kind: .airDrop,
                    text: String(
                        localized:
                            "AirDrop discoverability has an unrecognized preference value. It is not determined."
                    )))
        }

        let active = ipForwarding == true && (sharingBridgeUp || natEnabled == true)
        if active {
            findings.append(
                SharingExposureFinding(
                    kind: .internetSharingActive,
                    text: String(
                        localized:
                            "Internet Sharing appears active: IP forwarding is on and a sharing bridge or NAT configuration is present. The target interface was not read."
                    )))
        } else if ipForwarding == true {
            findings.append(
                SharingExposureFinding(
                    kind: .forwardingOn,
                    text: String(
                        localized:
                            "IP forwarding is on (net.inet.ip.forwarding = 1). This does not by itself show Internet Sharing; VPN and container tools also enable it."
                    )))
        }

        let forwardingQuiet = ipForwarding != true
        if forwardingQuiet && screenSharing != .loaded && fileSharing != .loaded
            && airDrop != .everyone && natEnabled != true && !sharingBridgeUp
        {
            findings.append(
                SharingExposureFinding(
                    kind: .noExposure,
                    text: String(
                        localized:
                            "No sharing service checked here is loaded or open: Screen Sharing and File Sharing are not loaded, AirDrop is not set to Everyone, and IP forwarding is not on."
                    )))
        }

        return SharingExposureReport(
            generatedAt: now, airDrop: airDrop, screenSharing: screenSharing,
            fileSharing: fileSharing, ipForwarding: ipForwarding,
            ipv6Forwarding: ipv6Forwarding, sharingBridgeUp: sharingBridgeUp,
            natEnabled: natEnabled, findings: findings)
    }
}
