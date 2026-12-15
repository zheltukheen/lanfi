import Foundation

/// One thing a block rule can be created from instead of typing a value by
/// hand: a running process, an installed application, or a process that holds a
/// socket right now.
public struct RuleTarget: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case running
        case application
        case socket
    }

    public let id: String
    public let name: String
    /// Secondary line: PID, bundle identifier or the app's location.
    public let detail: String
    public let scope: BlockRuleScope
    public let value: String
    public let kind: Kind

    public init(
        id: String, name: String, detail: String, scope: BlockRuleScope, value: String,
        kind: Kind
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.scope = scope
        self.value = value
        self.kind = kind
    }

    public var rule: ConnectionBlockRule {
        ConnectionBlockRule(scope: scope, value: value)
    }
}

public enum RuleTargetCatalog {
    /// A running process as AppKit describes it, reduced to what a rule needs.
    public struct RunningProcess: Hashable, Sendable {
        public let name: String
        public let pid: Int
        public let bundleIdentifier: String?
        /// Executable name, used for processes that own no application bundle.
        public let executable: String

        public init(name: String, pid: Int, bundleIdentifier: String?, executable: String) {
            self.name = name
            self.pid = pid
            self.bundleIdentifier = bundleIdentifier
            self.executable = executable
        }
    }

    /// An `*.app` on disk.
    public struct ApplicationBundle: Hashable, Sendable {
        public let name: String
        public let path: String
        public let bundleIdentifier: String?

        public init(name: String, path: String, bundleIdentifier: String?) {
            self.name = name
            self.path = path
            self.bundleIdentifier = bundleIdentifier
        }
    }

    /// Builds the picker's list: installed applications, merged with the
    /// processes that are running now.
    ///
    /// A running app wins over its bundle on disk so the row can show its PID;
    /// helpers and daemons that own no bundle are matched by executable name.
    public static func targets(
        running: [RunningProcess], applications: [ApplicationBundle]
    ) -> [RuleTarget] {
        var byName: [String: RuleTarget] = [:]
        var order: [String] = []

        for app in applications {
            let key = app.name.lowercased()
            guard byName[key] == nil else { continue }
            order.append(key)
            byName[key] = RuleTarget(
                id: "app|\(app.path)",
                name: app.name,
                detail: app.bundleIdentifier ?? app.path,
                scope: .application,
                value: app.name,
                kind: .application)
        }

        for process in running {
            let key = process.name.lowercased()
            let detail =
                process.bundleIdentifier.map { "PID \(process.pid) · \($0)" }
                ?? "PID \(process.pid) · \(process.executable)"
            if let existing = byName[key] {
                byName[key] = RuleTarget(
                    id: existing.id,
                    name: existing.name,
                    detail: detail,
                    scope: existing.scope,
                    value: existing.value,
                    kind: .running)
                continue
            }
            order.append(key)
            // A process without a bundle is matched by executable name, which
            // is what lsof reports; a bundled app matches its display name.
            let isApp = process.bundleIdentifier != nil
            byName[key] = RuleTarget(
                id: "pid|\(process.pid)",
                name: process.name,
                detail: detail,
                scope: isApp ? .application : .process,
                value: isApp ? process.name : process.executable,
                kind: .running)
        }

        return order.compactMap { byName[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
