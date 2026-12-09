import Foundation
import LanFiCore

/// One JSON document kept under a single `UserDefaults` key.
///
/// Nine stores spelled out the same tolerant read and write, and two of them
/// also spelled out their own date strategy. Both live here now, so a new
/// store is a few lines, every document uses the same encoding, and a corrupt
/// value reads as "nothing saved" instead of taking a call site down.
struct PreferencesJSON<Value: Codable> {
    enum Dates {
        /// Foundation's reference-date doubles. The default for most stores.
        case referenceDate
        /// Whole milliseconds, used where a value is read outside the app.
        case millisecondsSince1970
    }

    private let key: String
    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        _ key: AppSettingsKey, defaults: UserDefaults = .standard,
        dates: Dates = .referenceDate
    ) {
        self.key = key.rawValue
        self.defaults = defaults
        encoder = JSONEncoder()
        decoder = JSONDecoder()
        switch dates {
        case .referenceDate:
            break
        case .millisecondsSince1970:
            encoder.dateEncodingStrategy = .millisecondsSince1970
            decoder.dateDecodingStrategy = .millisecondsSince1970
        }
    }

    var rawKey: String { key }

    /// Nil when the key is absent, holds no data, or holds a document this
    /// build cannot decode.
    func load() -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(Value.self, from: data)
    }

    func load(default fallback: @autoclosure () -> Value) -> Value {
        load() ?? fallback()
    }

    func save(_ value: Value) {
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
