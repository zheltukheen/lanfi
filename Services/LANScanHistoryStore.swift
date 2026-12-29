import Foundation

/// Keeps the last finished scan so it can be shown separately from a new or
/// failed scan. One file, atomic write, and a typed failure for the caller.
final class LANScanHistoryStore {
    private let file: LocalJSONFile<LANScanArchive>
    private(set) var lastError: String?

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory).appendingPathComponent(
                "lan-last-scan.json"),
            dates: .iso8601, pretty: true)
    }

    func load() -> LANScanResult? {
        file.load()?.value
    }

    @discardableResult
    func save(_ result: LANScanResult) -> Bool {
        do {
            try file.write(LANScanArchive(result))
            lastError = nil
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }
}
