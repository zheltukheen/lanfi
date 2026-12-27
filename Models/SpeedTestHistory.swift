import Foundation

/// The Wi-Fi network a speed test ran on. Optional so old history files keep
/// decoding: measurements written before per-network grouping have no owner.
struct SpeedTestNetwork: Codable, Equatable, Sendable {
    let ssid: String
    let bssid: String?
    /// The interface and radio context of the measurement. Optional so old
    /// history files keep decoding as legacy network-level records.
    let interface: String?
    let band: WiFiBand?
    let channel: Int?

    init(
        ssid: String, bssid: String?, interface: String? = nil, band: WiFiBand? = nil,
        channel: Int? = nil
    ) {
        self.ssid = ssid
        self.bssid = bssid
        self.interface = interface
        self.band = band
        self.channel = channel
    }

    /// Network-level key: one SSID, or the BSSID for a hidden network.
    var networkKey: String {
        ssid.isEmpty ? (bssid?.uppercased() ?? "unknown") : ssid.lowercased()
    }

    /// Access-point-level key. Two radios with the same SSID and different
    /// BSSIDs, bands or interfaces stay separate. A legacy record without any
    /// AP context falls back to the network key.
    var apKey: String {
        var parts = [networkKey]
        if let bssid, !bssid.isEmpty { parts.append(bssid.uppercased()) }
        if let interface, !interface.isEmpty { parts.append(interface.lowercased()) }
        if let band, band != .unknown { parts.append("band\(band.rawValue)") }
        if let channel, channel > 0 { parts.append("ch\(channel)") }
        return parts.joined(separator: "|")
    }

    /// Kept for the history picker and existing callers: one bucket per AP.
    var key: String { apKey }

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
    var oldest: ThroughputMeasurement? { measurements.last }
    var testCount: Int { measurements.count }

    var averageDownloadMbps: Double? { average(measurements.map { $0.report.downloadMbps }) }
    var averageUploadMbps: Double? { average(measurements.map { $0.report.uploadMbps }) }
    var averageLatencyMilliseconds: Double? {
        average(measurements.map { $0.report.latencyMilliseconds })
    }
    var averageResponsiveness: Double? {
        average(measurements.map { $0.report.responsiveness })
    }

    /// Time span covered by this group's tests, oldest to newest.
    var period: DateInterval? {
        guard let newest = latest?.testedAt, let oldest = oldest?.testedAt else { return nil }
        return DateInterval(start: min(oldest, newest), end: max(oldest, newest))
    }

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

/// A history row chosen for the live link, with the age the dashboard needs
/// before it presents a workload verdict.
struct SpeedTestMatch: Equatable {
    let measurement: ThroughputMeasurement
    let age: TimeInterval
    let isStale: Bool

    var report: ThroughputReport { measurement.report }
    var network: SpeedTestNetwork? { measurement.network }
}

enum SpeedTestHistoryIndex {
    /// Measurements older than a day are shown as stale and do not produce a
    /// confident workload verdict.
    static let freshWindow: TimeInterval = 24 * 60 * 60

    /// Don't grade the active link with a measurement from a different network
    /// or a different AP of the same SSID.
    static func latestMatch(
        on network: NetworkModel, in history: [ThroughputMeasurement], now: Date = Date()
    ) -> SpeedTestMatch? {
        guard
            let sample = history.filter({ matches($0.network, network: network) })
                .max(by: { $0.testedAt < $1.testedAt })
        else { return nil }
        let age = max(0, now.timeIntervalSince(sample.testedAt))
        return SpeedTestMatch(measurement: sample, age: age, isStale: age > freshWindow)
    }

    static func latest(
        on network: NetworkModel, in history: [ThroughputMeasurement], now: Date = Date()
    ) -> ThroughputReport? {
        latestMatch(on: network, in: history, now: now)?.report
    }

    private static func matches(_ source: SpeedTestNetwork?, network: NetworkModel) -> Bool {
        guard let source else { return false }
        if !network.ssid.isEmpty {
            guard source.ssid.caseInsensitiveCompare(network.ssid) == .orderedSame else {
                return false
            }
        } else {
            guard
                !network.bssid.isEmpty,
                source.bssid?.caseInsensitiveCompare(network.bssid) == .orderedSame
            else { return false }
        }
        if !network.bssid.isEmpty, let recorded = source.bssid, !recorded.isEmpty {
            guard recorded.caseInsensitiveCompare(network.bssid) == .orderedSame else {
                return false
            }
        }
        if network.band != .unknown, let band = source.band, band != .unknown {
            guard band == network.band else { return false }
        }
        if network.channel > 0, let channel = source.channel, channel > 0 {
            guard channel == network.channel else { return false }
        }
        return true
    }

    /// Tests grouped by network, most recently tested first. Tests without a
    /// recorded network stay out of the per-network list; the All view still
    /// shows them.
    static func groups(_ measurements: [ThroughputMeasurement]) -> [SpeedTestNetworkHistory] {
        let attributed = measurements.filter { $0.network != nil }
        let grouped = Dictionary(grouping: attributed) { $0.network!.apKey }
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
    struct LoadResult {
        let items: [ThroughputMeasurement]
        let error: LocalJSONFileError?
        let unreadCount: Int
    }

    private let file: LocalJSONFile<[ThroughputMeasurement]>
    private let limit: Int
    private var readError: LocalJSONFileError?
    private(set) var lastError: LocalJSONFileError?

    init(directory: URL? = nil, limit: Int = 50, io: LocalJSONFileIO = .live) {
        let base = directory ?? LanFiPaths.support()
        file = LocalJSONFile(
            url: base.appendingPathComponent("speed-tests.json"), version: 1, io: io)
        self.limit = max(1, limit)
    }

    func loadResult() -> LoadResult {
        do {
            let records = try file.read() ?? []
            readError = nil
            lastError = nil
            let items = records.sorted { $0.testedAt < $1.testedAt }.suffix(limit).map { $0 }
            return LoadResult(items: items, error: nil, unreadCount: 0)
        } catch {
            let typed = (error as? LocalJSONFileError) ?? .readFailed(error.localizedDescription)
            readError = typed
            lastError = typed
            return LoadResult(items: [], error: typed, unreadCount: 1)
        }
    }

    func load() -> [ThroughputMeasurement] {
        loadResult().items
    }

    /// Refuses to replace a file that failed to load, so a damaged history is
    /// never erased by the next autosave. An explicit `clear()` resets this.
    @discardableResult
    func save(_ records: [ThroughputMeasurement]) -> Bool {
        guard readError == nil else {
            lastError = .unreadableFileNotOverwritten
            return false
        }
        let trimmed = records.sorted { $0.testedAt < $1.testedAt }.suffix(limit)
        do {
            try file.write(Array(trimmed))
            lastError = nil
            return true
        } catch {
            lastError = (error as? LocalJSONFileError) ?? .writeFailed(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func clear() -> Bool {
        do {
            try file.remove()
            readError = nil
            lastError = nil
            return true
        } catch {
            lastError = (error as? LocalJSONFileError) ?? .deleteFailed(error.localizedDescription)
            return false
        }
    }
}
