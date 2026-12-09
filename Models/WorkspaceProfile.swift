import LanFiCore
import Foundation

struct WorkspaceProfile: Codable, Identifiable {
    let id: UUID
    var name: String
    var filter: FilterProfile
    var columns: [ColumnDefinition]
    var coloringRules: [ColoringRule]
    var customFilters: [CustomFilter]
    var activeFilterId: String?
    var createdAt: Date

    static func new(
        name: String,
        filter: FilterProfile,
        columns: [ColumnDefinition],
        coloringRules: [ColoringRule],
        customFilters: [CustomFilter],
        activeFilterId: String?
    ) -> WorkspaceProfile {
        WorkspaceProfile(
            id: UUID(), name: name, filter: filter, columns: columns,
            coloringRules: coloringRules, customFilters: customFilters,
            activeFilterId: activeFilterId, createdAt: Date()
        )
    }
}

final class WorkspaceProfileStore {
    private let store: PreferencesJSON<[WorkspaceProfile]>

    init(defaults: UserDefaults = .standard) {
        store = PreferencesJSON(.workspaceProfiles, defaults: defaults)
    }

    func load() -> [WorkspaceProfile] { store.load() ?? [] }

    func save(_ profiles: [WorkspaceProfile]) { store.save(profiles) }
}
