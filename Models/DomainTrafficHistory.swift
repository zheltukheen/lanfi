import Foundation

/// P3.6 — per-domain traffic history, folded from the HAR archives the user
/// opens in LanFi.
///
/// Unlike `AppTrafficHistory`, which samples `nettop` byte deltas per app, a HAR
/// carries the host and the measured transfer size of each request, so these
/// totals are the bytes actually observed for that host — never a share of an
/// app total guessed from hit counts. Only the host name and the byte counts are
/// kept: no URL, path, query string, cookie or payload.
struct DomainTrafficHistory: Codable, Equatable, Sendable {
    /// host -> hour key ("yyyy-MM-dd'T'HH") -> volume.
    var domains: [String: [String: TrafficVolume]] = [:]
    var updatedAt: Date?

    static let empty = DomainTrafficHistory()
    static let retentionDays = 7

    /// Folds every entry of a HAR into the hourly bucket of its start time.
    /// Entries with no measured bytes (a cache hit has a transfer size of 0)
    /// are skipped rather than recorded as zero.
    @discardableResult
    mutating func record(
        _ traffic: HARTraffic, at date: Date = Date(), calendar: Calendar = .current
    ) -> Bool {
        var recorded = false
        for entry in traffic.entries {
            guard let domain = DomainAttributionRules.normalize(entry.host) else { continue }
            let volume = TrafficVolume(
                received: UInt64(max(0, entry.response.transferSize)),
                sent: UInt64(entry.request.postData?.byteCount ?? 0))
            guard !volume.isEmpty else { continue }
            let key = AppTrafficHistory.hourKey(entry.started ?? date, calendar: calendar)
            domains[domain, default: [:]][key, default: TrafficVolume()] += volume
            recorded = true
        }
        if recorded { updatedAt = date }
        return recorded
    }

    func volume(
        forDomain domain: String, on day: Date = Date(), calendar: Calendar = .current
    ) -> TrafficVolume {
        let prefix = AppTrafficHistory.dayPrefix(day, calendar: calendar)
        return (domains[domain] ?? [:]).reduce(TrafficVolume()) { partial, entry in
            guard entry.key.hasPrefix(prefix) else { return partial }
            return partial + entry.value
        }
    }

    func dayTotal(on day: Date = Date(), calendar: Calendar = .current) -> TrafficVolume {
        domains.keys.reduce(TrafficVolume()) { $0 + volume(forDomain: $1, on: day, calendar: calendar) }
    }

    func topDomains(
        on day: Date = Date(), limit: Int = 6, calendar: Calendar = .current
    ) -> [(domain: String, volume: TrafficVolume)] {
        domains.map {
            (domain: $0.key, volume: volume(forDomain: $0.key, on: day, calendar: calendar))
        }
        .filter { !$0.volume.isEmpty }
        .sorted { lhs, rhs in
            if lhs.volume.total != rhs.volume.total { return lhs.volume.total > rhs.volume.total }
            return lhs.domain.localizedStandardCompare(rhs.domain) == .orderedAscending
        }
        .prefix(max(0, limit))
        .map { $0 }
    }

    mutating func prune(
        now: Date = Date(), keepDays: Int = retentionDays, calendar: Calendar = .current
    ) {
        guard let cutoff = calendar.date(byAdding: .day, value: -keepDays, to: now) else { return }
        let cutoffPrefix = AppTrafficHistory.dayPrefix(cutoff, calendar: calendar)
        for domain in domains.keys {
            domains[domain] = (domains[domain] ?? [:]).filter {
                String($0.key.prefix(10)) >= cutoffPrefix
            }
        }
        domains = domains.filter { !$0.value.isEmpty }
    }

    /// CSV of the aggregated per-domain totals for one day.
    func csv(on day: Date = Date(), calendar: Calendar = .current) -> String {
        var lines = ["date,domain,received_bytes,sent_bytes"]
        for (domain, volume) in topDomains(on: day, limit: Int.max, calendar: calendar) {
            lines.append(
                "\(AppTrafficHistory.dayPrefix(day, calendar: calendar)),\(Self.escape(domain)),\(volume.received),\(volume.sent)"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func escape(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
