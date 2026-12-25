import Foundation

/// Persists the last diagnostics runs so monitoring survives app restarts.
final class DiagnosticsHistoryStore {
    struct LoadResult {
        let reports: [DiagnosticsReport]
        let error: LocalJSONFileError?
        let unreadCount: Int
    }

    private let file: LocalJSONFile<[DiagnosticsReport]>
    private let limit: Int
    private var readError: LocalJSONFileError?
    private(set) var lastError: LocalJSONFileError?

    init(directory: URL? = nil, limit: Int = 12, io: LocalJSONFileIO = .live) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory)
                .appendingPathComponent("diagnostics-history.json"),
            version: 1,
            io: io)
        self.limit = max(1, limit)
    }

    func loadResult() -> LoadResult {
        do {
            let reports = try file.read() ?? []
            readError = nil
            lastError = nil
            let items = reports.sorted { $0.startedAt < $1.startedAt }.suffix(limit).map { $0 }
            return LoadResult(reports: items, error: nil, unreadCount: 0)
        } catch {
            let typed = (error as? LocalJSONFileError) ?? .readFailed(error.localizedDescription)
            readError = typed
            lastError = typed
            return LoadResult(reports: [], error: typed, unreadCount: 1)
        }
    }

    func load() -> [DiagnosticsReport] {
        loadResult().reports
    }

    /// Refuses to replace a file that failed to load, so a damaged history is
    /// never erased by the next autosave. An explicit `clear()` resets this.
    @discardableResult
    func save(_ reports: [DiagnosticsReport]) -> Bool {
        guard readError == nil else {
            lastError = .unreadableFileNotOverwritten
            return false
        }
        let trimmed = reports.sorted { $0.startedAt < $1.startedAt }.suffix(limit)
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
