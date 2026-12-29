import Foundation

enum NetworkMonitorTab: String, CaseIterable, Identifiable, Sendable {
    case overview, routes, configuration, path, router, bonjour, stack, neighbors

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return String(localized: "Overview")
        case .routes: return String(localized: "Routes")
        case .configuration: return String(localized: "DHCP & IPv6")
        case .path: return String(localized: "Proxy & MTU")
        case .router: return String(localized: "Router services")
        case .bonjour: return String(localized: "Bonjour services")
        case .stack: return String(localized: "TCP/IP stack")
        case .neighbors: return String(localized: "Neighbors")
        }
    }
}

enum NetworkMonitorLoadPhase: String, Equatable, Sendable {
    case idle, loading, loaded, failed
}

/// One tab's read state. A failed read keeps the previous successful value and
/// date, so the UI can show stale data next to the error instead of an empty
/// list. An empty list is shown only after a read that succeeded.
struct NetworkMonitorLoadState: Equatable, Sendable {
    var phase: NetworkMonitorLoadPhase = .idle
    var source: String?
    var lastSuccessAt: Date?
    var errorMessage: String?
    var isEmpty = false

    var isLoading: Bool { phase == .loading }
    var hasLoaded: Bool { lastSuccessAt != nil }
    var showsInitialProgress: Bool { phase == .loading && lastSuccessAt == nil }
    var showsError: Bool { phase == .failed }
    var showsEmptyResult: Bool { phase == .loaded && isEmpty }
    var isBusy: Bool { isLoading }

    mutating func begin(source: String) {
        phase = .loading
        self.source = source
        errorMessage = nil
    }

    mutating func succeed(at date: Date, source: String, isEmpty: Bool = false) {
        phase = .loaded
        self.source = source
        lastSuccessAt = date
        errorMessage = nil
        self.isEmpty = isEmpty
    }

    mutating func fail(_ message: String) {
        phase = .failed
        errorMessage = message
    }
}

enum DHCPLeaseHealth: String, Equatable, Sendable {
    case active
    case expiring
    case expired
    case infinite
    case unknown
}

/// One lease: status is computed against the time the ledger was read, never
/// against the view's clock. Missing fields stay explicitly missing.
struct DHCPLeasePresentation: Equatable, Sendable {
    static let expiryWarningSeconds: TimeInterval = 600

    let lease: DHCPLeaseSnapshot
    let health: DHCPLeaseHealth
    let expiryText: String
    let offeredDNSText: String
    let serviceDNSText: String

    init(lease: DHCPLeaseSnapshot, at date: Date) {
        self.lease = lease
        if lease.isInfiniteLease {
            health = .infinite
            expiryText = String(localized: "infinite")
        } else if let expiry = lease.leaseExpiry {
            let remaining = expiry.timeIntervalSince(date)
            if remaining < 0 {
                health = .expired
            } else if remaining <= Self.expiryWarningSeconds {
                health = .expiring
            } else {
                health = .active
            }
            expiryText = String(
                format: String(localized: "expires %@"),
                expiry.formatted(date: .abbreviated, time: .shortened))
        } else if let seconds = lease.leaseSeconds {
            health = .active
            expiryText = String(format: String(localized: "%lld seconds supplied"), Int(seconds))
        } else {
            health = .unknown
            expiryText = String(localized: "not reported")
        }
        offeredDNSText =
            lease.offeredDNSServers.isEmpty
            ? String(localized: "not supplied")
            : lease.offeredDNSServers.joined(separator: ", ")
        serviceDNSText =
            lease.stateDNSServers.isEmpty
            ? String(localized: "not set")
            : lease.stateDNSServers.joined(separator: ", ")
    }

    var statusLabel: String {
        switch health {
        case .active: return String(localized: "Active")
        case .expiring: return String(localized: "Renewal soon")
        case .expired: return String(localized: "Expired")
        case .infinite: return String(localized: "Infinite lease")
        case .unknown: return String(localized: "Lease time unknown")
        }
    }

    func leaseSummary() -> String {
        expiryText
    }
}

enum RouterServicesOutcome: String, Equatable, Sendable {
    case responded
    case partial
    case noneResponded
    case unknown

    init(report: RouterServicesReport) {
        let kinds = Set(report.findings.map(\.kind))
        let found: Set<RouterServicesFinding.Kind> = [
            .upnpFound, .natPMPFound, .pcpFound, .externalIP, .mappings,
        ]
        let notFound: Set<RouterServicesFinding.Kind> = [
            .upnpNotFound, .natPMPNotFound, .pcpNotFound,
        ]
        let hasFound = !kinds.isDisjoint(with: found)
        let hasNotFound = !kinds.isDisjoint(with: notFound)
        if hasFound && hasNotFound {
            self = .partial
        } else if hasFound {
            self = .responded
        } else if hasNotFound {
            self = .noneResponded
        } else {
            self = .unknown
        }
    }

    var label: String {
        switch self {
        case .responded: return String(localized: "Router services responded")
        case .partial: return String(localized: "Partial response from router services")
        case .noneResponded: return String(localized: "No router service responded")
        case .unknown: return String(localized: "Router services status unknown")
        }
    }
}

enum BonjourAuditOutcome: String, Equatable, Sendable {
    case observed
    case empty
    case permissionDenied
    case failed

    init(report: BonjourServiceAuditReport) {
        let kinds = Set(report.findings.map(\.kind))
        if kinds.contains(.permissionDenied) {
            self = .permissionDenied
        } else if kinds.contains(.unavailable) {
            self = .failed
        } else if report.services.isEmpty {
            self = .empty
        } else {
            self = .observed
        }
    }

    var label: String {
        switch self {
        case .observed: return String(localized: "Services observed")
        case .empty: return String(localized: "No services observed")
        case .permissionDenied: return String(localized: "Local Network access denied")
        case .failed: return String(localized: "Bonjour check failed")
        }
    }
}

struct StackSamplePresentation: Equatable, Sendable {
    let report: TCPIPStackAuditReport

    /// True only when at least one counter pair was readable. Otherwise the
    /// delta is unknown, not zero.
    var hasMeasuredDelta: Bool {
        report.ipMeasured || report.ip6Measured || report.udpMeasured || report.icmp6Measured
    }

    var hadCounterReset: Bool { report.delta.counterResets > 0 }

    var deltaStateLabel: String {
        if !hasMeasuredDelta { return String(localized: "Delta unknown") }
        if hadCounterReset { return String(localized: "Counter reset in window") }
        return String(localized: "Delta over interval")
    }
}

struct NeighborInterfaceGroup: Identifiable, Equatable, Sendable {
    let interface: String
    let entries: [NeighborEntry]

    var id: String { interface }
}

enum NeighborTablePresentation {
    /// Groups neighbors by interface name (never nil) so rows with the same IP
    /// on two interfaces stay distinct and readable.
    static func groups(for report: NeighborTableAuditReport) -> [NeighborInterfaceGroup] {
        let grouped = Dictionary(grouping: report.entries) { $0.interface ?? "—" }
        return grouped.keys.sorted().map { key in
            NeighborInterfaceGroup(
                interface: key,
                entries: grouped[key, default: []].sorted {
                    ($0.family.rawValue, $0.ip) < ($1.family.rawValue, $1.ip)
                })
        }
    }
}
