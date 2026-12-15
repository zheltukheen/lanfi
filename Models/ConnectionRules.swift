import AppKit
import Combine
import Foundation
import LanFiCore

// MARK: - Block rules

extension BlockRuleScope {
    var title: String {
        switch self {
        case .application: return String(localized: "Application")
        case .process: return String(localized: "Process name")
        case .pid: return String(localized: "Process ID")
        case .remoteHost: return String(localized: "Remote host")
        case .port: return String(localized: "Local or remote port")
        case .user: return String(localized: "User")
        }
    }

    var hint: String {
        switch self {
        case .application: return String(localized: "Matches the app name owning the socket.")
        case .process: return String(localized: "Matches the executable name, including helpers.")
        case .pid: return String(localized: "Matches one process instance.")
        case .remoteHost: return String(localized: "Matches the remote address.")
        case .port: return String(localized: "Matches a port on either endpoint.")
        case .user: return String(localized: "Matches the socket owner.")
        }
    }
}

/// What a LanFi connection rule can actually do.
///
/// LanFi has no packet filter, no root helper and no kernel extension, so a
/// rule never drops traffic by itself: it marks matching sockets and feeds the
/// termination action. The UI reads this instead of repeating the limitation
/// in several places, and a real enforcement path can add cases later without
/// rewriting the copy at every call site.
enum RuleEnforcement: String, CaseIterable, Identifiable, Equatable {
    case advisory

    var id: String { rawValue }

    var title: String { String(localized: "Advisory") }

    var summary: String {
        String(localized: "Marks matching sockets; does not filter packets.")
    }

    /// The full explanation lives next to the summary so Settings, Help and
    /// future onboarding can reuse one paragraph instead of restating it.
    var detail: String {
        String(
            localized:
                "LanFi has no root helper and installs no packet filter. A rule marks every matching socket in Sockets and Traffic, and you can terminate the processes that own them. macOS will not let LanFi kill processes owned by other users."
        )
    }

    var icon: String { "hand.raised" }

    /// The tooltip on the shield that opens a rule menu from a row.
    var menuHelp: String { String(localized: "Create an advisory rule from this row") }
}

extension ConnectionBlockRule {
    /// Every rule is advisory today; see `RuleEnforcement`.
    var enforcement: RuleEnforcement { .advisory }

    /// One sentence for the confirmation banner both screens show; the copy
    /// used to be duplicated at each call site.
    static func addedNotice(for rule: ConnectionBlockRule) -> String {
        String(localized: "Added rule: \(rule.scope.title) \(rule.value)")
    }

    func matches(_ connection: OpenConnection) -> Bool {
        switch scope {
        case .application:
            return connection.applicationName.compare(value, options: .caseInsensitive)
                == .orderedSame
        case .process:
            return connection.process.compare(value, options: .caseInsensitive) == .orderedSame
        case .pid:
            return String(connection.pid) == value
        case .remoteHost:
            return connection.remoteHost.compare(value, options: .caseInsensitive)
                == .orderedSame
        case .port:
            return connection.localPort == value || connection.remotePort == value
        case .user:
            return connection.user.compare(value, options: .caseInsensitive) == .orderedSame
        }
    }

    /// Rules that a per-process traffic row can satisfy (nettop exposes no
    /// endpoints, so host and port rules cannot apply there).
    func matches(process: String, pid: Int) -> Bool {
        switch scope {
        case .application:
            let app = NSRunningApplication(processIdentifier: pid_t(pid))?.localizedName ?? process
            return app.compare(value, options: .caseInsensitive) == .orderedSame
        case .process:
            return process.compare(value, options: .caseInsensitive) == .orderedSame
        case .pid:
            return String(pid) == value
        case .remoteHost, .port, .user:
            return false
        }
    }
}

enum ConnectionBlockRuleMatcher {
    static func matches(_ connection: OpenConnection, rules: [ConnectionBlockRule]) -> Bool {
        rules.contains { $0.isEnabled && $0.matches(connection) }
    }

    static func matches(
        process: String, pid: Int, rules: [ConnectionBlockRule]
    ) -> Bool {
        rules.contains { $0.isEnabled && $0.matches(process: process, pid: pid) }
    }

    static func matching(
        _ connections: [OpenConnection], rules: [ConnectionBlockRule]
    ) -> [OpenConnection] {
        connections.filter { matches($0, rules: rules) }
    }
}

/// Persists rules in `~/Library/Application Support/LanFi/block-rules.json`.
final class ConnectionBlockRuleStore {
    private let file: LocalJSONFile<[ConnectionBlockRule]>

    init(directory: URL? = nil) {
        let base = directory ?? LanFiPaths.support()
        file = LocalJSONFile(url: base.appendingPathComponent("block-rules.json"))
    }

    func load() -> [ConnectionBlockRule] {
        file.load() ?? []
    }

    func save(_ rules: [ConnectionBlockRule]) {
        file.save(rules)
    }
}

// MARK: - Observable rule list

final class ConnectionRulesModel: ObservableObject {
    @Published private(set) var rules: [ConnectionBlockRule] = []
    private let store: ConnectionBlockRuleStore

    init(store: ConnectionBlockRuleStore = ConnectionBlockRuleStore()) {
        self.store = store
        rules = store.load()
    }

    func add(_ rule: ConnectionBlockRule) {
        guard !rules.contains(where: { $0.scope == rule.scope && $0.value == rule.value })
        else { return }
        rules.append(rule)
        persist()
    }

    /// Saves an edited rule in place, keeping its id and creation date, so a
    /// changed scope or value does not read as a different rule.
    func update(_ rule: ConnectionBlockRule) {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }) else {
            add(rule)
            return
        }
        rules[index] = rule
        persist()
    }

    func setEnabled(_ isEnabled: Bool, id: UUID) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[index].isEnabled = isEnabled
        persist()
    }

    func remove(id: UUID) {
        rules.removeAll { $0.id == id }
        persist()
    }

    func removeAll() {
        rules = []
        persist()
    }

    // MARK: Moving rules between machines

    struct ImportResult: Equatable {
        var added = 0
        var updated = 0
    }

    func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(rules)
    }

    /// Merges a rules file into the current set. A rule with the same id — or
    /// the same scope and value — is replaced rather than duplicated, so
    /// importing the same file twice changes nothing.
    func importData(_ data: Data) throws -> ImportResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded: [ConnectionBlockRule]
        do {
            decoded = try decoder.decode([ConnectionBlockRule].self, from: data)
        } catch {
            // The app's own store writes dates as reference-time doubles.
            decoded = try JSONDecoder().decode([ConnectionBlockRule].self, from: data)
        }
        var result = ImportResult()
        for rule in decoded {
            let value = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if let index = rules.firstIndex(where: {
                $0.id == rule.id || ($0.scope == rule.scope && $0.value == rule.value)
            }) {
                rules[index] = ConnectionBlockRule(
                    id: rules[index].id, scope: rule.scope, value: value, note: rule.note,
                    createdAt: rules[index].createdAt, isEnabled: rule.isEnabled)
                result.updated += 1
            } else {
                rules.append(
                    ConnectionBlockRule(
                        id: rule.id, scope: rule.scope, value: value, note: rule.note,
                        createdAt: rule.createdAt, isEnabled: rule.isEnabled))
                result.added += 1
            }
        }
        persist()
        return result
    }

    private func persist() { store.save(rules) }
}

// MARK: - Endpoint helpers

extension OpenConnection {
    /// Bundle display name of the owning app, falling back to the executable
    /// name for daemons and helpers.
    var applicationName: String {
        NSRunningApplication(processIdentifier: pid_t(pid))?.localizedName ?? process
    }
}
