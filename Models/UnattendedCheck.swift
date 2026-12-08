import Foundation

/// G35 — one scheduled connectivity check and its recorded verdict.
///
/// A profile names which probes run, how often, and when a run counts as a
/// failure. Everything here is pure: the service owns the timer and the
/// probes, and these values decide what the probe results mean.

enum ConnectivityCheckKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case gateway
    case dns
    case http
    case speed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gateway: return String(localized: "Gateway")
        case .dns: return String(localized: "DNS")
        case .http: return String(localized: "HTTP")
        case .speed: return String(localized: "Speed")
        }
    }

    /// The kinds that read a user-supplied address from the profile.
    var usesTarget: Bool { self == .http }
}

enum ConnectivityCheckOutcome: String, Codable, Sendable {
    case passed
    case failed
    case skipped

    var title: String {
        switch self {
        case .passed: return String(localized: "Passed")
        case .failed: return String(localized: "Failed")
        case .skipped: return String(localized: "Skipped")
        }
    }
}

/// One probe's answer inside a run.
struct ConnectivityCheckItem: Codable, Equatable, Identifiable, Sendable {
    var kind: ConnectivityCheckKind
    var outcome: ConnectivityCheckOutcome
    var detail: String
    var latencyMilliseconds: Int?

    var id: ConnectivityCheckKind { kind }

    var symbolName: String {
        switch outcome {
        case .passed: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .skipped: return "minus.circle"
        }
    }
}

/// The run verdict: any failure fails the run, a run with nothing measured is
/// skipped, and a run with at least one pass and no failure passes. A skipped
/// probe never fails a run on its own.
enum ConnectivityRunVerdict: String, Codable, Sendable {
    case passed
    case failed
    case skipped

    init(items: [ConnectivityCheckItem]) {
        if items.contains(where: { $0.outcome == .failed }) {
            self = .failed
        } else if items.contains(where: { $0.outcome == .passed }) {
            self = .passed
        } else {
            self = .skipped
        }
    }

    var title: String {
        switch self {
        case .passed: return String(localized: "Passed")
        case .failed: return String(localized: "Failed")
        case .skipped: return String(localized: "Skipped")
        }
    }
}

struct ConnectivityCheckProfile: Codable, Identifiable, Equatable, Sendable {
    static let intervalRange = 5...1440

    var id: UUID
    var name: String
    var enabled: Bool
    var intervalMinutes: Int
    /// Ordered, so a run lists its probes in the order the user chose.
    var checks: [ConnectivityCheckKind]
    var httpTarget: String
    /// A run whose slowest measured probe is above this fails. Nil disables
    /// the latency threshold instead of inventing one.
    var maxLatencyMilliseconds: Int?

    init(
        id: UUID = UUID(),
        name: String = String(localized: "Connectivity"),
        enabled: Bool = true,
        intervalMinutes: Int = 15,
        checks: [ConnectivityCheckKind] = [.gateway, .dns, .http],
        httpTarget: String = "http://captive.apple.com/hotspot-detect.html",
        maxLatencyMilliseconds: Int? = 2_000
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.intervalMinutes = intervalMinutes
        self.checks = Self.unique(checks)
        self.httpTarget = httpTarget
        self.maxLatencyMilliseconds = maxLatencyMilliseconds
    }

    /// The seeded profile is off: the connectivity watchdog already runs out
    /// of the box, so a second check must be the user's choice.
    static let `default` = ConnectivityCheckProfile(enabled: false)

    /// Older files can hold an out-of-range interval or a repeated probe; the
    /// schedule and the run both read this instead of the raw value.
    var clampedInterval: Int {
        min(max(intervalMinutes, Self.intervalRange.lowerBound), Self.intervalRange.upperBound)
    }

    var normalizedChecks: [ConnectivityCheckKind] {
        Self.unique(checks)
    }

    var httpURL: URL? {
        guard let url = URL(string: httpTarget),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            url.host != nil
        else { return nil }
        return url
    }

    /// True when the profile has never run or its interval has elapsed.
    func isDue(lastRun: Date?, now: Date) -> Bool {
        guard enabled, !normalizedChecks.isEmpty else { return false }
        guard let lastRun else { return true }
        return now.timeIntervalSince(lastRun) >= Double(clampedInterval) * 60
    }

    /// The next planned run. Nil means "due now" (no run recorded yet).
    func nextRun(after lastRun: Date?) -> Date? {
        guard enabled, let lastRun else { return nil }
        return lastRun.addingTimeInterval(Double(clampedInterval) * 60)
    }

    private static func unique(_ kinds: [ConnectivityCheckKind]) -> [ConnectivityCheckKind] {
        var seen = Set<ConnectivityCheckKind>()
        return kinds.filter { seen.insert($0).inserted }
    }
}

/// One recorded pass/fail row. Profiles can be edited or deleted, so the run
/// keeps the name it ran under as well as the id.
struct ConnectivityCheckRun: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var profileID: UUID
    var profileName: String
    var startedAt: Date
    var finishedAt: Date
    var items: [ConnectivityCheckItem]
    var verdict: ConnectivityRunVerdict
    /// The slowest measured probe, so one number ranks runs.
    var latencyMilliseconds: Int?
    var failedKinds: [ConnectivityCheckKind]

    init(
        id: UUID = UUID(),
        profile: ConnectivityCheckProfile,
        items: [ConnectivityCheckItem],
        startedAt: Date,
        finishedAt: Date
    ) {
        self.id = id
        self.profileID = profile.id
        self.profileName = profile.name
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.items = items
        self.verdict = ConnectivityRunVerdict(items: items)
        self.latencyMilliseconds = items.compactMap(\.latencyMilliseconds).max()
        self.failedKinds = items.filter { $0.outcome == .failed }.map(\.kind)
    }

    var durationMilliseconds: Int {
        max(0, Int(finishedAt.timeIntervalSince(startedAt) * 1000))
    }

    /// One machine line for the timeline and the report.
    var summary: String {
        String(
            format: String(localized: "%@ · %@"),
            verdict.title,
            items.map { "\($0.kind.title) \($0.outcome.title)" }.joined(separator: ", "))
    }
}

/// The single trend row a profile's runs produce. Two runs are two points in
/// one trend, not two rows.
struct ConnectivityRunTrend: Equatable, Sendable {
    struct Point: Equatable, Sendable {
        var at: Date
        var verdict: ConnectivityRunVerdict
        var latencyMilliseconds: Int?
    }

    var profileID: UUID
    var profileName: String
    var points: [Point]

    /// Share of judged runs that passed, ignoring skipped ones. Nil when no
    /// run was judged.
    var passRate: Double? {
        let judged = points.filter { $0.verdict != .skipped }
        guard !judged.isEmpty else { return nil }
        return Double(judged.filter { $0.verdict == .passed }.count) / Double(judged.count)
    }

    static func make(
        runs: [ConnectivityCheckRun], profileID: UUID, since: Date? = nil
    ) -> ConnectivityRunTrend? {
        let matching =
            runs
            .filter { $0.profileID == profileID }
            .filter { run in since.map { cutoff in run.startedAt >= cutoff } ?? true }
            .sorted { $0.startedAt < $1.startedAt }
        guard !matching.isEmpty else { return nil }
        return ConnectivityRunTrend(
            profileID: profileID,
            profileName: matching.last?.profileName ?? "",
            points: matching.map {
                Point(
                    at: $0.startedAt, verdict: $0.verdict,
                    latencyMilliseconds: $0.latencyMilliseconds)
            })
    }
}
