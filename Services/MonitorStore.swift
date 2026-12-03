import Foundation

/// Persists the rolling Wi-Fi monitor snapshot next to the other LanFi stores.
final class MonitorStore {
    private let file: LocalJSONFile<MonitorSnapshot>

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory).appendingPathComponent("monitor.json"))
    }

    func load() -> MonitorSnapshot {
        file.load() ?? .empty
    }

    func save(_ snapshot: MonitorSnapshot, retention: MonitorRetention, now: Date = Date()) {
        var trimmed = snapshot
        trimmed.trim(retention: retention.interval, now: now)
        file.save(trimmed)
    }

    func clear() {
        file.clear()
    }
}
