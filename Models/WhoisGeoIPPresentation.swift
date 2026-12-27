import Foundation
import LanFiCore

/// The mode of the shared Whois & GeoIP screen. My IP is a separate explicit
/// mode, not a property of the editable target field.
enum WhoisGeoIPMode: Equatable, Sendable {
    case target
    case myIP
}

enum WhoisGeoIPOutcome: Equatable, Sendable {
    case idle
    case running
    case complete
    case partial(whoisReady: Bool, geoReady: Bool)
    case failed
}

enum WhoisGeoIPStatusTone: Equatable, Sendable {
    case neutral
    case running
    case good
    case warning
    case bad
}

enum WhoisGeoIPSubstate: Equatable, Sendable {
    case idle
    case running
    case ready
    case failed

    var label: String {
        switch self {
        case .idle: return String(localized: "Ready")
        case .running: return String(localized: "Looking up…")
        case .ready: return String(localized: "Done")
        case .failed: return String(localized: "Failed")
        }
    }
}

/// Pure state of the shared screen: one target, two explicit subresults, each
/// with its own state, source and checked time. A result from an old target or
/// from the other mode is never shown under the current input.
struct WhoisGeoIPPresentation: Equatable, Sendable {
    let mode: WhoisGeoIPMode
    let target: String
    let whoisRunning: Bool
    let geoRunning: Bool
    let whoisReport: WhoisReport?
    let geoReport: GeoIPReport?
    let whoisError: String?
    let geoError: String?
    let whoisResultTarget: String?
    let geoResultTarget: String?
    let geoResultWasMyIP: Bool
    let whoisCheckedAt: Date?
    let geoCheckedAt: Date?

    private var normalizedTarget: String {
        target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func matchesTarget(_ value: String?) -> Bool {
        guard !normalizedTarget.isEmpty, let value else { return false }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == normalizedTarget
    }

    var activeWhoisReport: WhoisReport? {
        guard mode == .target, matchesTarget(whoisResultTarget) else { return nil }
        return whoisReport
    }

    var activeWhoisError: String? {
        guard mode == .target, matchesTarget(whoisResultTarget) else { return nil }
        return whoisError
    }

    var activeWhoisRunning: Bool {
        mode == .target && whoisRunning && matchesTarget(whoisResultTarget)
    }

    private var geoMatches: Bool {
        if mode == .myIP { return geoResultWasMyIP }
        return !geoResultWasMyIP && matchesTarget(geoResultTarget)
    }

    var activeGeoReport: GeoIPReport? {
        guard geoMatches else { return nil }
        return geoReport
    }

    var activeGeoError: String? {
        guard geoMatches else { return nil }
        return geoError
    }

    var activeGeoRunning: Bool {
        geoMatches && geoRunning
    }

    var hasWhoisContent: Bool {
        activeWhoisRunning || activeWhoisReport != nil || activeWhoisError != nil
    }

    var hasGeoContent: Bool {
        activeGeoRunning || activeGeoReport != nil || activeGeoError != nil
    }

    var hasContent: Bool { hasWhoisContent || hasGeoContent }
    var isRunning: Bool { whoisRunning || geoRunning }

    var outcome: WhoisGeoIPOutcome {
        if activeWhoisRunning || activeGeoRunning { return .running }
        if mode == .myIP {
            if activeGeoReport != nil { return .complete }
            if activeGeoError != nil { return .failed }
            return .idle
        }
        let whoisReady = activeWhoisReport != nil
        let geoReady = activeGeoReport != nil
        let whoisFailed = activeWhoisError != nil
        let geoFailed = activeGeoError != nil
        if !whoisReady && !geoReady && !whoisFailed && !geoFailed { return .idle }
        if whoisReady && geoReady { return .complete }
        if whoisReady || geoReady {
            return .partial(whoisReady: whoisReady, geoReady: geoReady)
        }
        return .failed
    }

    var statusText: String {
        switch outcome {
        case .running:
            return String(localized: "Looking up…")
        case .idle:
            return String(localized: "Ready")
        case .complete:
            if mode == .myIP {
                return activeGeoReport?.ip ?? String(localized: "Done")
            }
            return activeWhoisReport?.name ?? activeGeoReport?.ip ?? String(localized: "Done")
        case .partial(let whoisReady, let geoReady):
            if whoisReady && !geoReady {
                return activeGeoError == nil
                    ? String(localized: "Partial result: Whois ready, GeoIP unavailable.")
                    : String(localized: "Partial result: Whois ready, GeoIP failed.")
            }
            return activeWhoisError == nil
                ? String(localized: "Partial result: GeoIP ready, Whois unavailable.")
                : String(localized: "Partial result: GeoIP ready, Whois failed.")
        case .failed:
            return String(localized: "Failed")
        }
    }

    var statusTone: WhoisGeoIPStatusTone {
        switch outcome {
        case .idle: return .neutral
        case .running: return .running
        case .complete: return .good
        case .partial: return .warning
        case .failed: return .bad
        }
    }

    var whoisState: WhoisGeoIPSubstate {
        if activeWhoisRunning { return .running }
        if activeWhoisReport != nil { return .ready }
        if activeWhoisError != nil { return .failed }
        return .idle
    }

    var geoState: WhoisGeoIPSubstate {
        if activeGeoRunning { return .running }
        if activeGeoReport != nil { return .ready }
        if activeGeoError != nil { return .failed }
        return .idle
    }
}

struct WhoisGeoIPCopyDocument: Equatable, Sendable {
    let lines: [String]

    var text: String { lines.joined(separator: "\n") }
    var lineCount: Int { lines.count }
}

enum WhoisGeoIPCopy {
    static func timestamp(_ date: Date?) -> String {
        guard let date else { return "—" }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func whois(
        report: WhoisReport, source: String = "RDAP", checkedAt: Date? = nil
    ) -> WhoisGeoIPCopyDocument {
        var lines = [
            "LanFi Whois \(report.query)",
            "Source: \(source)",
            "Checked: \(timestamp(checkedAt))",
            "",
            "Object: \(report.objectType.isEmpty ? "—" : report.objectType)",
            "Name: \(report.name.isEmpty ? "—" : report.name)",
            "Handle: \(report.handle ?? "—")",
            "Registrar: \(report.registrar ?? "—")",
            "Statuses: \(report.statuses.isEmpty ? "—" : report.statuses.joined(separator: ", "))",
            "Nameservers: \(report.nameservers.isEmpty ? "—" : report.nameservers.joined(separator: ", "))",
            "",
            "Events: \(report.events.count)",
        ]
        for event in report.events {
            lines.append("\(event.action)\t\(timestamp(event.date))")
        }
        return WhoisGeoIPCopyDocument(lines: lines)
    }

    static func geoIP(
        report: GeoIPReport, source: String = "ipwho.is", checkedAt: Date? = nil
    ) -> WhoisGeoIPCopyDocument {
        let location = report.locationLine.isEmpty ? "—" : report.locationLine
        return WhoisGeoIPCopyDocument(
            lines: [
                "LanFi GeoIP \(report.query)",
                "Source: \(source)",
                "Checked: \(timestamp(checkedAt))",
                "",
                "IP: \(report.ip)",
                "Type: \(report.type.isEmpty ? "—" : report.type)",
                "Location: \(location)",
                "Country: \(report.country.isEmpty ? "—" : report.country) (\(report.countryCode.isEmpty ? "—" : report.countryCode))",
                "ASN: \(report.asn.map { "AS\($0)" } ?? "—")",
                "Organization: \(report.organization.isEmpty ? "—" : report.organization)",
                "ISP: \(report.isp.isEmpty ? "—" : report.isp)",
                "Coordinates: \(report.coordinateText)",
                "Timezone: \(report.timezone.isEmpty ? "—" : report.timezone) \(report.utcOffset)",
            ])
    }
}

/// Long registration fields stay available in full instead of being clipped
/// by a table row.
enum WhoisRecordPresentation {
    static let longValueThreshold = 80

    static func isLong(_ value: String) -> Bool {
        value.count > longValueThreshold
    }

    static func longLines(for report: WhoisReport) -> [String] {
        var lines: [String] = []
        for value in [report.name, report.handle ?? "", report.registrar ?? ""]
        where isLong(value) {
            lines.append(value)
        }
        for status in report.statuses where isLong(status) {
            lines.append(status)
        }
        for nameserver in report.nameservers where isLong(nameserver) {
            lines.append(nameserver)
        }
        for event in report.events where isLong(event.action) {
            lines.append("\(event.action)\t\(WhoisGeoIPCopy.timestamp(event.date))")
        }
        return lines
    }
}
