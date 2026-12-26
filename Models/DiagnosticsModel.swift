import Foundation
import LanFiCore

enum DiagnosticStatus: Int, Codable, Comparable {
    case pending = 0
    case running = 1
    case pass = 2
    case warning = 3
    case fail = 4
    case skipped = 5

    static func < (lhs: DiagnosticStatus, rhs: DiagnosticStatus) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .pending: return "Pending"
        case .running: return "Running"
        case .pass: return "Pass"
        case .warning: return "Warning"
        case .fail: return "Fail"
        case .skipped: return "Skipped"
        }
    }
}

enum DiagnosticCategory: String, Codable, CaseIterable, Identifiable {
    case link
    case network
    case dns
    case internet
    case performance
    case security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .link: return "Wi-Fi link"
        case .network: return "Local network"
        case .dns: return "DNS"
        case .internet: return "Internet"
        case .performance: return "Performance"
        case .security: return "Security"
        }
    }

    var systemImage: String {
        switch self {
        case .link: return "wifi"
        case .network: return "network"
        case .dns: return "server.rack"
        case .internet: return "globe"
        case .performance: return "speedometer"
        case .security: return "lock.shield"
        }
    }
}

struct DiagnosticCheck: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let category: DiagnosticCategory
    let status: DiagnosticStatus
    let value: String
    let detail: String
    let durationMilliseconds: Int?
    var recommendation: String? = nil
}

struct DiagnosticsReport: Identifiable, Equatable, Codable {
    let id: String
    let startedAt: Date
    let finishedAt: Date
    let snapshot: LinkSnapshot
    let checks: [DiagnosticCheck]
    /// The ordered path verdict. Older stored history has no value here.
    var pathDiagnosis: PathDiagnosis? = nil
    /// Quick or Full check. Older stored history has no value here.
    var mode: DiagnosticsRunMode? = nil

    var overall: DiagnosticStatus {
        if checks.contains(where: { $0.status == .fail }) { return .fail }
        if checks.contains(where: { $0.status == .warning }) { return .warning }
        if checks.contains(where: { $0.status == .pass }) { return .pass }
        return .pending
    }

    var failedCount: Int { checks.filter { $0.status == .fail }.count }
    var warningCount: Int { checks.filter { $0.status == .warning }.count }
    var passedCount: Int { checks.filter { $0.status == .pass }.count }
    var duration: TimeInterval { finishedAt.timeIntervalSince(startedAt) }

    var healthScore: Int {
        let scored = checks.filter { $0.status != .skipped && $0.status != .pending }
        guard !scored.isEmpty else { return 0 }
        let points = scored.reduce(0) { total, check in
            switch check.status {
            case .pass: return total + 100
            case .warning: return total + 55
            case .fail: return total
            default: return total + 50
            }
        }
        return points / scored.count
    }

    var summary: String {
        if checks.isEmpty { return String(localized: "No diagnostics run") }
        if failedCount > 0 {
            let key =
                warningCount == 1
                ? "%lld failed, %lld warning" : "%lld failed, %lld warnings"
            return String(
                format: String(localized: String.LocalizationValue(key)),
                failedCount, warningCount)
        }
        if warningCount > 0 {
            let key =
                warningCount == 1
                ? "%lld warning, %lld passed" : "%lld warnings, %lld passed"
            return String(
                format: String(localized: String.LocalizationValue(key)),
                warningCount, passedCount)
        }
        return String(
            format: String(localized: "All %lld checks passed"), passedCount)
    }
}

struct LinkSnapshot: Equatable, Codable {
    let interfaceName: String?
    let ssid: String?
    let bssid: String?
    let powerOn: Bool
    let serviceActive: Bool
    let rssi: Int?
    let noise: Int?
    let snr: Int?
    let transmitRateMbps: Double?
    let channel: Int?
    let band: String?
    let widthMHz: Int?
    let security: String?
    let ipv4Addresses: [String]
    let ipv6Addresses: [String]
    let router: String?
    let dnsServers: [String]

    static let empty = LinkSnapshot(
        interfaceName: nil,
        ssid: nil,
        bssid: nil,
        powerOn: false,
        serviceActive: false,
        rssi: nil,
        noise: nil,
        snr: nil,
        transmitRateMbps: nil,
        channel: nil,
        band: nil,
        widthMHz: nil,
        security: nil,
        ipv4Addresses: [],
        ipv6Addresses: [],
        router: nil,
        dnsServers: []
    )

    var isConnected: Bool {
        // The SSID and BSSID are hidden unless Location access is granted, so
        // they cannot be the only proof of an association. An active radio with
        // a configured IPv4 address is connected even when macOS keeps the
        // network name private; requiring the name made every denied Location
        // request look like a dead Wi-Fi link.
        guard powerOn else { return false }
        return ssid != nil || bssid != nil || !ipv4Addresses.isEmpty
    }

    var primaryIPv4: String? { ipv4Addresses.first }
}

// MARK: - Internet check verdict

enum DiagnosticsRunMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case quick
    case full

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quick: return String(localized: "Quick")
        case .full: return String(localized: "Full")
        }
    }
}

enum DiagnosticVerdict: String, Equatable, Sendable {
    case unknown
    case healthy
    case localNetwork
    case router
    case provider
    case dns
    case web

    var title: String {
        switch self {
        case .unknown: return String(localized: "Not enough data")
        case .healthy: return String(localized: "Everything looks fine")
        case .localNetwork: return String(localized: "Most likely your Wi-Fi")
        case .router: return String(localized: "Most likely your router")
        case .provider: return String(localized: "Most likely your provider")
        case .dns: return String(localized: "Most likely DNS")
        case .web: return String(localized: "Most likely the website")
        }
    }

    var detail: String {
        switch self {
        case .unknown:
            return String(localized: "The run did not measure any layer. Run the check again.")
        case .healthy:
            return String(localized: "This Mac, the Wi-Fi, the router, DNS and the web all answer normally.")
        case .localNetwork:
            return String(
                localized: "The Wi-Fi link is weak or has no address. Move closer to the router, or reconnect.")
        case .router:
            return String(
                localized: "The Wi-Fi link is fine, but the router does not answer. Reboot it and check the cable.")
        case .provider:
            return
                "The router answers, but packets are lost or delayed past it. This is usually the line or the provider."
        case .dns:
            return String(localized: "The connection works, but name resolution fails. Check the DNS servers.")
        case .web:
            return String(
                localized:
                    "DNS and the router are fine, but the web check fails. The site or an upstream service is down.")
        }
    }

    var isProblem: Bool { self != .healthy && self != .unknown }
}
