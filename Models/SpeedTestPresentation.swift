import Foundation

/// Where the shown result came from. A saved result loaded at launch, a result
/// finished in this session and the previous result kept while a new test runs
/// must not look the same.
enum SpeedTestResultSource: Equatable, Sendable {
    case current
    case saved
    case previous
}

/// Date, network and age of the displayed result. A historical result is
/// always tied to the network it measured and to the time it ran.
struct SpeedTestResultContext: Equatable, Sendable {
    let testedAt: Date
    let network: SpeedTestNetwork?
    let ageSeconds: TimeInterval
    let source: SpeedTestResultSource

    var isPrevious: Bool { source == .previous }

    var networkLabel: String {
        network?.displayName ?? String(localized: "Network not recorded")
    }

    var apDetail: String? {
        network?.connectionDetail
    }
}

extension SpeedTestNetwork {
    /// Access-point details for the result and history cards: BSSID, interface,
    /// band and channel. Missing fields from legacy records stay missing.
    var connectionDetail: String? {
        var parts: [String] = []
        if let bssid, !bssid.isEmpty { parts.append(bssid) }
        if let interface, !interface.isEmpty { parts.append(interface) }
        if let band, band != .unknown { parts.append(band.label) }
        if let channel, channel > 0 {
            parts.append(String(format: String(localized: "Channel %lld"), channel))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Schedule state kept apart from the next-run time: Off is visible, and a
/// disabled schedule never shows a next run.
struct SpeedTestScheduleState: Equatable, Sendable {
    let schedule: SpeedTestSchedule
    let nextRun: Date?

    var isOff: Bool { schedule == .off }
    var showsNextRun: Bool { !isOff && nextRun != nil }
}

/// One network's history reading: count, period, latest values, averages and
/// deltas. A missing value stays nil, so the screen shows a dash, not zero.
struct SpeedTestHistorySummary: Equatable, Sendable {
    let network: SpeedTestNetwork
    let testCount: Int
    let latest: ThroughputReport?
    let latestAt: Date?
    let previousAt: Date?
    let periodStart: Date?
    let periodEnd: Date?
    let averageDownloadMbps: Double?
    let averageUploadMbps: Double?
    let averageLatencyMilliseconds: Double?
    let downloadDeltaMbps: Double?
    let uploadDeltaMbps: Double?
    let latencyDeltaMilliseconds: Double?
    let grade: String?

    init(group: SpeedTestNetworkHistory) {
        network = group.network
        testCount = group.testCount
        latest = group.latest?.report
        latestAt = group.latest?.testedAt
        previousAt = group.previous?.testedAt
        periodStart = group.period?.start
        periodEnd = group.period?.end
        averageDownloadMbps = group.averageDownloadMbps
        averageUploadMbps = group.averageUploadMbps
        averageLatencyMilliseconds = group.averageLatencyMilliseconds
        downloadDeltaMbps = group.downloadDeltaMbps
        uploadDeltaMbps = group.uploadDeltaMbps
        latencyDeltaMilliseconds = group.latencyDeltaMilliseconds
        grade = group.latest?.bufferbloatGrade
    }

    var hasPrevious: Bool { previousAt != nil }
    var hasAnyDelta: Bool {
        downloadDeltaMbps != nil || uploadDeltaMbps != nil
            || latencyDeltaMilliseconds != nil
    }
}
