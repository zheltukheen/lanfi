import Foundation

/// The Wi-Fi network a speed test ran on. Optional so old history files keep
/// decoding: measurements written before per-network grouping have no owner.
struct SpeedTestNetwork: Codable, Equatable, Sendable {
    let ssid: String
    let bssid: String?

    /// Groups all radios of one SSID together; hidden networks fall back to the
    /// BSSID, and a fully unknown test gets its own bucket.
    var key: String {
        ssid.isEmpty ? (bssid?.uppercased() ?? "unknown") : ssid.lowercased()
    }

    var displayName: String {
        if !ssid.isEmpty { return ssid }
        if let bssid { return bssid }
        return String(localized: "Unknown network")
    }
}

struct ThroughputMeasurement: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let report: ThroughputReport
    let network: SpeedTestNetwork?

    init(id: UUID = UUID(), report: ThroughputReport, network: SpeedTestNetwork? = nil) {
        self.id = id
        self.report = report
        self.network = network
    }

    var testedAt: Date { report.testedAt }
    var bufferbloatGrade: String? { report.bufferbloatGrade }
}

/// One network's tests, newest first, with the deltas the history screen shows.
struct SpeedTestNetworkHistory: Identifiable, Equatable {
    let network: SpeedTestNetwork
    let measurements: [ThroughputMeasurement]

    var id: String { network.key }
    var latest: ThroughputMeasurement? { measurements.first }
    var previous: ThroughputMeasurement? { measurements.dropFirst().first }
    var testCount: Int { measurements.count }

    var averageDownloadMbps: Double? { average(measurements.map { $0.report.downloadMbps }) }
    var averageUploadMbps: Double? { average(measurements.map { $0.report.uploadMbps }) }

    var downloadDeltaMbps: Double? {
        delta(latest?.report.downloadMbps, previous?.report.downloadMbps)
    }

    var uploadDeltaMbps: Double? {
        delta(latest?.report.uploadMbps, previous?.report.uploadMbps)
    }

    var latencyDeltaMilliseconds: Double? {
        delta(latest?.report.latencyMilliseconds, previous?.report.latencyMilliseconds)
    }

    private func average(_ values: [Double?]) -> Double? {
        let present = values.compactMap { $0 }
        guard !present.isEmpty else { return nil }
        return present.reduce(0, +) / Double(present.count)
    }

    private func delta(_ latest: Double?, _ previous: Double?) -> Double? {
        guard let latest, let previous else { return nil }
        return latest - previous
    }
}

enum SpeedTestHistoryIndex {
    /// Don't grade the active link with a measurement from a different network.
    static func latest(on network: NetworkModel, in history: [ThroughputMeasurement]) -> ThroughputReport? {
        history.filter { sample in
            guard let source = sample.network else { return false }
            if !network.ssid.isEmpty { return source.ssid == network.ssid }
            return !network.bssid.isEmpty && source.bssid?.uppercased() == network.bssid.uppercased()
        }.max { $0.testedAt < $1.testedAt }?.report
    }

    /// Tests grouped by network, most recently tested first. Tests without a
    /// recorded network stay out of the per-network list; the All view still
    /// shows them.
    static func groups(_ measurements: [ThroughputMeasurement]) -> [SpeedTestNetworkHistory] {
        let attributed = measurements.filter { $0.network != nil }
        let grouped = Dictionary(grouping: attributed) { $0.network!.key }
        return
            grouped
            .compactMap { _, items -> SpeedTestNetworkHistory? in
                guard let network = items.first?.network else { return nil }
                return SpeedTestNetworkHistory(
                    network: network,
                    measurements: items.sorted { $0.testedAt > $1.testedAt })
            }
            .sorted {
                ($0.latest?.testedAt ?? .distantPast) > ($1.latest?.testedAt ?? .distantPast)
            }
    }

    static func measurements(
        _ measurements: [ThroughputMeasurement], for key: String?
    ) -> [ThroughputMeasurement] {
        let filtered =
            key == nil
            ? measurements
            : measurements.filter { $0.network?.key == key }
        return filtered.sorted { $0.testedAt > $1.testedAt }
    }
}

enum SpeedTestSchedule: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case hourly
    case everySixHours
    case daily

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return String(localized: "Off")
        case .hourly: return String(localized: "Every hour")
        case .everySixHours: return String(localized: "Every 6 hours")
        case .daily: return String(localized: "Once a day")
        }
    }

    var interval: TimeInterval? {
        switch self {
        case .off: return nil
        case .hourly: return 60 * 60
        case .everySixHours: return 6 * 60 * 60
        case .daily: return 24 * 60 * 60
        }
    }

    func isDue(lastRun: Date?, now: Date = Date()) -> Bool {
        guard let interval else { return false }
        guard let lastRun else { return true }
        return now.timeIntervalSince(lastRun) >= interval
    }

    func nextRun(after lastRun: Date?) -> Date? {
        guard let interval else { return nil }
        guard let lastRun else { return Date() }
        return lastRun.addingTimeInterval(interval)
    }
}

final class ThroughputHistoryStore {
    private let file: LocalJSONFile<[ThroughputMeasurement]>
    private let limit: Int

    init(directory: URL? = nil, limit: Int = 50) {
        let base = directory ?? LanFiPaths.support()
        file = LocalJSONFile(url: base.appendingPathComponent("speed-tests.json"))
        self.limit = max(1, limit)
    }

    func load() -> [ThroughputMeasurement] {
        guard let records = file.load() else { return [] }
        return records.sorted { $0.testedAt < $1.testedAt }.suffix(limit).map { $0 }
    }

    func save(_ records: [ThroughputMeasurement]) {
        let trimmed = records.sorted { $0.testedAt < $1.testedAt }.suffix(limit)
        file.save(Array(trimmed))
    }

    func clear() {
        file.clear()
    }
}
