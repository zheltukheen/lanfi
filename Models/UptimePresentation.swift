import Foundation

enum UptimePeriod: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return String(localized: "Day")
        case .week: return String(localized: "Week")
        case .month: return String(localized: "Month")
        }
    }

    var seconds: TimeInterval {
        switch self {
        case .day: return 24 * 60 * 60
        case .week: return 7 * 24 * 60 * 60
        case .month: return 30 * 24 * 60 * 60
        }
    }
}

enum UptimeCondition: String, Equatable, Sendable {
    case pending
    case up
    case down
    case stale
    case paused

    var label: String {
        switch self {
        case .pending: return String(localized: "Pending")
        case .up: return String(localized: "Up")
        case .down: return String(localized: "Down")
        case .stale: return String(localized: "Stale")
        case .paused: return String(localized: "Paused")
        }
    }
}

enum UptimeConditionResolver {
    /// A disabled target is paused. A target with no check is pending. A check
    /// older than twice its interval (at least ten minutes) is stale, so a
    /// stopped or sleeping scheduler cannot look up or down.
    static func condition(
        target: UptimeTarget, lastCheck: UptimeCheck?, now: Date
    ) -> UptimeCondition {
        guard target.enabled else { return .paused }
        guard let lastCheck else { return .pending }
        let interval = Double(max(1, target.intervalMinutes)) * 60
        let staleAfter = max(interval * 2, 600)
        if now.timeIntervalSince(lastCheck.at) > staleAfter { return .stale }
        return lastCheck.isUp ? .up : .down
    }
}

/// Summary of one target for the selected period. The chart and these numbers
/// use the same filtered checks; a period without checks has no values rather
/// than zeroes.
struct UptimePeriodSummary: Equatable, Sendable {
    let period: UptimePeriod
    let checks: [UptimeCheck]
    let uptimePercent: Double?
    let averageLatencyMilliseconds: Double?
    let outageCount: Int?
    let lastCheck: UptimeCheck?

    init(checks allChecks: [UptimeCheck], period: UptimePeriod, now: Date) {
        self.period = period
        let cutoff = now.addingTimeInterval(-period.seconds)
        let filtered = allChecks.filter { $0.at >= cutoff }.sorted { $0.at < $1.at }
        checks = filtered
        lastCheck = filtered.last
        guard !filtered.isEmpty else {
            uptimePercent = nil
            averageLatencyMilliseconds = nil
            outageCount = nil
            return
        }
        let upCount = filtered.filter(\.isUp).count
        uptimePercent = Double(upCount) / Double(filtered.count) * 100
        let latencies = filtered.compactMap(\.latencyMilliseconds)
        averageLatencyMilliseconds =
            latencies.isEmpty ? nil : latencies.reduce(0, +) / Double(latencies.count)
        var outages = 0
        var previous: Bool?
        for check in filtered {
            if UptimeTransition.event(previousUp: previous, currentUp: check.isUp) == .down {
                outages += 1
            }
            previous = check.isUp
        }
        outageCount = outages
    }

    var isEmpty: Bool { checks.isEmpty }

    var uptimeTitle: String {
        String(format: String(localized: "Uptime (%@)"), period.title)
    }

    var averageLatencyTitle: String {
        String(format: String(localized: "Average latency (%@)"), period.title)
    }

    var outagesTitle: String {
        String(format: String(localized: "Outages (%@)"), period.title)
    }

    var checksTitle: String {
        String(format: String(localized: "Checks (%@)"), period.title)
    }
}

struct UptimeRemovalResult: Equatable, Sendable {
    let requested: Int
    let removed: Int
    let errorMessage: String?

    var succeeded: Bool { errorMessage == nil && removed == requested }

    var message: String {
        if let errorMessage { return errorMessage }
        if removed == 1 {
            return String(localized: "Removed 1 target and its check history.")
        }
        return String(
            format: String(localized: "Removed %lld targets and their check history."), removed)
    }
}
