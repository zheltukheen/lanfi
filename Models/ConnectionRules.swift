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

    /// Returns a message when the write failed; nil means the rules landed.
    @discardableResult
    func save(_ rules: [ConnectionBlockRule]) -> String? {
        do {
            try file.write(rules)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

// MARK: - Observable rule list

final class ConnectionRulesModel: ObservableObject {
    @Published private(set) var rules: [ConnectionBlockRule] = []
    /// A rule that is being written right now. The row says pending instead of
    /// showing the new state as active before the write succeeds.
    @Published private(set) var pendingRuleIDs: Set<UUID> = []
    /// Per-row apply errors shown on the same rule row.
    @Published private(set) var rowErrors: [UUID: String] = [:]
    @Published private(set) var lastError: String?
    private let store: ConnectionBlockRuleStore

    init(store: ConnectionBlockRuleStore = ConnectionBlockRuleStore()) {
        self.store = store
        rules = store.load()
    }

    @discardableResult
    func add(_ rule: ConnectionBlockRule) -> String? {
        guard !rules.contains(where: { $0.scope == rule.scope && $0.value == rule.value })
        else { return nil }
        return commit(rules + [rule], affected: [rule.id])
    }

    /// Saves an edited rule in place, keeping its id and creation date, so a
    /// changed scope or value does not read as a different rule. A failed write
    /// leaves the old rule in place and returns the error for that row.
    @discardableResult
    func update(_ rule: ConnectionBlockRule) -> String? {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }) else {
            return add(rule)
        }
        var next = rules
        next[index] = rule
        return commit(next, affected: [rule.id])
    }

    @discardableResult
    func setEnabled(_ isEnabled: Bool, id: UUID) -> String? {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return nil }
        var next = rules
        next[index].isEnabled = isEnabled
        return commit(next, affected: [id])
    }

    @discardableResult
    func remove(id: UUID) -> String? {
        guard rules.contains(where: { $0.id == id }) else { return nil }
        let next = rules.filter { $0.id != id }
        return commit(next, affected: [id])
    }

    @discardableResult
    func removeAll() -> String? {
        guard !rules.isEmpty else { return nil }
        let affected = Set(rules.map(\.id))
        return commit([], affected: affected)
    }

    func clearRowError(_ id: UUID) {
        rowErrors.removeValue(forKey: id)
    }

    /// Applies a change only after the store accepted it. A failed write rolls
    /// the in-memory list back and keeps the error for the same rule row.
    @discardableResult
    private func commit(_ next: [ConnectionBlockRule], affected: Set<UUID>) -> String? {
        pendingRuleIDs.formUnion(affected)
        defer { pendingRuleIDs.subtract(affected) }
        if let error = store.save(next) {
            let message = String(
                format: String(localized: "Could not save rules: %@"), error)
            lastError = message
            for id in affected { rowErrors[id] = message }
            return message
        }
        rules = next
        lastError = nil
        for id in affected { rowErrors.removeValue(forKey: id) }
        return nil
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
        var next = rules
        for rule in decoded {
            let value = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if let index = next.firstIndex(where: {
                $0.id == rule.id || ($0.scope == rule.scope && $0.value == rule.value)
            }) {
                next[index] = ConnectionBlockRule(
                    id: next[index].id, scope: rule.scope, value: value, note: rule.note,
                    createdAt: next[index].createdAt, isEnabled: rule.isEnabled)
                result.updated += 1
            } else {
                next.append(
                    ConnectionBlockRule(
                        id: rule.id, scope: rule.scope, value: value, note: rule.note,
                        createdAt: rule.createdAt, isEnabled: rule.isEnabled))
                result.added += 1
            }
        }
        let affected = Set(next.map(\.id))
        if let error = commit(next, affected: affected) { throw RuleStoreError(message: error) }
        return result
    }

    struct RuleStoreError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}

// MARK: - Endpoint helpers

extension OpenConnection {
    /// Bundle display name of the owning app, falling back to the executable
    /// name for daemons and helpers.
    var applicationName: String {
        NSRunningApplication(processIdentifier: pid_t(pid))?.localizedName ?? process
    }
}
