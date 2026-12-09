import LanFiCore
import Foundation

struct ColumnProfile: Codable, Identifiable {
    let id: UUID
    var name: String
    var columns: [ColumnDefinition]
    let createdAt: Date

    static func new(name: String, columns: [ColumnDefinition]) -> ColumnProfile {
        ColumnProfile(id: UUID(), name: name, columns: columns, createdAt: Date())
    }
}

final class ColumnProfileStore {
    private let store: PreferencesJSON<[ColumnProfile]>

    init(defaults: UserDefaults = .standard) {
        store = PreferencesJSON(
            .columnProfiles, defaults: defaults, dates: .millisecondsSince1970)
    }

    func profiles() -> [ColumnProfile] { store.load() ?? [] }

    func save(_ profiles: [ColumnProfile]) { store.save(profiles) }
}
