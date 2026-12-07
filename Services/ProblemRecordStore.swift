import Foundation

/// Persists the finding records next to the monitor history they point into.
final class ProblemRecordStore {
    private let file: LocalJSONFile<[ProblemRecord]>

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory)
                .appendingPathComponent("problem-records.json"))
    }

    func load() -> [ProblemRecord] {
        file.load() ?? []
    }

    func save(_ records: [ProblemRecord]) {
        file.save(Array(records.prefix(ProblemRecordPolicy.maximumRecords)))
    }

    func clear() {
        file.clear()
    }
}
