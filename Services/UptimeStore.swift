import Foundation

final class UptimeStore {
    private let file: LocalJSONFile<UptimeStoreSnapshot>
    private let retention: TimeInterval
    private let maximumChecks: Int
    private(set) var lastError: LocalJSONFileError?

    init(
        directory: URL? = nil,
        retention: TimeInterval = 7 * 24 * 60 * 60,
        maximumChecks: Int = 5_000
    ) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory).appendingPathComponent("uptime.json"))
        self.retention = retention
        self.maximumChecks = max(100, maximumChecks)
    }

    func load(now: Date = Date()) -> UptimeStoreSnapshot {
        guard let snapshot = file.load() else { return .empty }
        return trim(snapshot, now: now)
    }

    @discardableResult
    func save(_ snapshot: UptimeStoreSnapshot, now: Date = Date()) -> Bool {
        do {
            try file.write(trim(snapshot, now: now))
            lastError = nil
            return true
        } catch {
            lastError = (error as? LocalJSONFileError) ?? .writeFailed(error.localizedDescription)
            return false
        }
    }

    func clear() {
        file.clear()
    }

    private func trim(_ snapshot: UptimeStoreSnapshot, now: Date) -> UptimeStoreSnapshot {
        let cutoff = now.addingTimeInterval(-retention)
        var checks = snapshot.checks.filter { $0.at >= cutoff }
        if checks.count > maximumChecks {
            checks = Array(checks.suffix(maximumChecks))
        }
        return UptimeStoreSnapshot(targets: snapshot.targets, checks: checks)
    }
}
