import Combine
import Foundation
import LanFiCore

/// The one address the user is investigating.
///
/// Every host/domain field in the toolkit binds its text through
/// `ToolTargetField`, so a value typed in Ping is already filled in when the
/// user opens Traceroute, MTR, GeoIP, Whois, DNS, TLS, Port Scan, Path Check or
/// iperf3. The last five distinct accepted endpoints are offered from the
/// field's history menu and persist across launches.
@MainActor
final class AnalysisTarget: ObservableObject {
    static let shared = AnalysisTarget()

    @Published var value: String {
        didSet { defaults.set(value, forKey: AppSettingsKey.toolkitTarget.rawValue) }
    }
    @Published private(set) var history: [String]

    private let defaults: UserDefaults
    private static let historyLimit = 5

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        value = defaults.string(forKey: AppSettingsKey.toolkitTarget.rawValue) ?? ""
        let stored = defaults.stringArray(forKey: AppSettingsKey.toolkitTargetHistory.rawValue) ?? []
        var seen = Set<String>()
        var cleaned: [String] = []
        for raw in stored {
            guard let parsed = ToolTarget.parse(raw) else { continue }
            let endpoint = ToolTarget(host: parsed.host.lowercased(), port: parsed.port).display
            let key = endpoint.lowercased()
            guard seen.insert(key).inserted else { continue }
            cleaned.append(endpoint)
            if cleaned.count == Self.historyLimit { break }
        }
        history = cleaned
        if cleaned != stored {
            defaults.set(cleaned, forKey: AppSettingsKey.toolkitTargetHistory.rawValue)
        }
    }

    /// Updates the shared draft without recording history (used while typing).
    func adopt(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != value else { return }
        value = trimmed
    }

    func clearHistory() {
        history = []
        defaults.removeObject(forKey: AppSettingsKey.toolkitTargetHistory.rawValue)
    }

    /// Records a normalized endpoint that was actually submitted for a run or
    /// picked from the menu. Invalid input is rejected and changes nothing.
    func remember(_ raw: String) {
        guard let parsed = ToolTarget.parse(raw) else { return }
        let endpoint = ToolTarget(host: parsed.host.lowercased(), port: parsed.port).display
        value = endpoint
        history.removeAll { $0.caseInsensitiveCompare(endpoint) == .orderedSame }
        history.insert(endpoint, at: 0)
        if history.count > Self.historyLimit {
            history.removeLast(history.count - Self.historyLimit)
        }
        defaults.set(history, forKey: AppSettingsKey.toolkitTargetHistory.rawValue)
    }
}
