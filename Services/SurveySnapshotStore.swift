import Foundation

/// Persists the named survey variations. The same local JSON pattern as the
/// other survey stores; capped at `SurveySnapshot.maximumCount` so a long
/// project does not grow without bound.
final class SurveySnapshotStore {
    private let file: LocalJSONFile<[SurveySnapshot]>

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory)
                .appendingPathComponent("survey-snapshots.json"))
    }

    func load() -> [SurveySnapshot] {
        (file.load() ?? []).sorted { $0.savedAt > $1.savedAt }
    }

    func save(_ snapshots: [SurveySnapshot]) throws {
        let capped = Array(
            snapshots.sorted { $0.savedAt > $1.savedAt }.prefix(SurveySnapshot.maximumCount))
        try file.write(capped)
    }

    func clear() {
        file.clear()
    }
}
