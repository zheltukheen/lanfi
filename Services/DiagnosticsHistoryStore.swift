import Foundation

/// Persists the last diagnostics runs so monitoring survives app restarts.
final class DiagnosticsHistoryStore {
    private let file: LocalJSONFile<[DiagnosticsReport]>
    private let limit: Int

    init(directory: URL? = nil, limit: Int = 12) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory)
                .appendingPathComponent("diagnostics-history.json"))
        self.limit = max(1, limit)
    }

    func load() -> [DiagnosticsReport] {
        guard let reports = file.load() else { return [] }
        return reports.sorted { $0.startedAt < $1.startedAt }.suffix(limit).map { $0 }
    }

    func save(_ reports: [DiagnosticsReport]) {
        let trimmed = reports.sorted { $0.startedAt < $1.startedAt }.suffix(limit)
        file.save(Array(trimmed))
    }

    func clear() {
        file.clear()
    }
}
