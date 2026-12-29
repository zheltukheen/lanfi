import Foundation
import LanFiCore

/// Grouping choice on the Sockets tab.
enum SocketGroupMode: String, CaseIterable, Identifiable {
    case socket
    case process

    var id: String { rawValue }

    var title: String {
        switch self {
        case .socket: return String(localized: "By socket")
        case .process: return String(localized: "By process")
        }
    }
}

/// Grouping choice on the Traffic tab.
enum TrafficGroupMode: String, CaseIterable, Identifiable {
    case application
    case process

    var id: String { rawValue }

    var title: String {
        switch self {
        case .application: return String(localized: "By app")
        case .process: return String(localized: "By process")
        }
    }
}

enum ConnectionsPhase: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

/// Totals shown above a hierarchical list. `total`, `visible` and `selected`
/// are separate numbers, and unknown rows stay counted as unknown.
struct ConnectionsSummary: Equatable {
    let total: Int
    let visible: Int
    let selected: Int
    let unknown: Int
    let ruleMatched: Int

    var unknownRateText: String {
        guard total > 0 else { return "—" }
        return String(format: "%.0f%% unknown", Double(unknown) / Double(total) * 100)
    }
}

/// Stable row keys for selection. A process replacement that reuses the same
/// PID has a different process name and therefore a different row ID.
enum ConnectionTableRowID {
    static func connection(_ connection: OpenConnection) -> String {
        "c|\(connection.process)|\(connection.pid)|\(connection.transport)|\(connection.local)|\(connection.remote)|\(connection.state)"
    }

    static func process(_ row: ProcessTrafficDelta) -> String {
        "p|\(row.process)|\(row.pid)"
    }
}

enum ConnectionTableRow: Identifiable, Equatable {
    case group(ConnectionSocketGroup)
    case connection(OpenConnection)

    var id: String {
        switch self {
        case .group(let group): return "g|\(group.id)"
        case .connection(let connection): return ConnectionTableRowID.connection(connection)
        }
    }

    var connection: OpenConnection? {
        if case .connection(let connection) = self { return connection }
        return nil
    }
}

/// Pure hierarchy and scope for the Sockets table. Filtering happens before
/// grouping, so a hidden child never leaves its group and never stays selected.
struct ConnectionsTablePresentation: Equatable {
    let connections: [OpenConnection]
    let query: String
    let mode: SocketGroupMode
    let expanded: Set<String>
    let selectedID: String?
    let rules: [ConnectionBlockRule]

    var filtered: [OpenConnection] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return connections }
        return connections.filter { connection in
            connection.process.localizedCaseInsensitiveContains(needle)
                || connection.remote.localizedCaseInsensitiveContains(needle)
                || connection.local.localizedCaseInsensitiveContains(needle)
                || String(connection.pid).contains(needle)
        }
    }

    var groups: [ConnectionSocketGroup] {
        switch mode {
        case .socket: return ConnectionGrouping.bySocket(filtered)
        case .process: return ConnectionGrouping.byProcess(filtered)
        }
    }

    var rows: [ConnectionTableRow] {
        var result: [ConnectionTableRow] = []
        for group in groups {
            result.append(.group(group))
            if expanded.contains(group.id) {
                result.append(contentsOf: group.connections.map(ConnectionTableRow.connection))
            }
        }
        return result
    }

    var selectedRowID: String? {
        guard let selectedID else { return nil }
        return rows.contains(where: { $0.id == selectedID }) ? selectedID : nil
    }

    var selectedConnection: OpenConnection? {
        selectedRowID.flatMap { id in
            rows.first(where: { $0.id == id })?.connection
        }
    }

    var matchingConnections: [OpenConnection] {
        ConnectionBlockRuleMatcher.matching(connections, rules: rules)
    }

    var unknownExposureCount: Int {
        connections.filter { $0.exposure == .unknown }.count
    }

    var summary: ConnectionsSummary {
        ConnectionsSummary(
            total: connections.count, visible: filtered.count,
            selected: selectedConnection == nil ? 0 : 1,
            unknown: unknownExposureCount,
            ruleMatched: matchingConnections.count)
    }

    var scopeText: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return String(
                format: String(localized: "All sockets · showing %lld of %lld"),
                filtered.count, connections.count)
        }
        return String(
            format: String(localized: "Filter “%@” · showing %lld of %lld"),
            trimmed, filtered.count, connections.count)
    }

    static func copyText(
        connections: [OpenConnection], selectedID: String?, scope: ConnectionsCopyScope
    ) -> String {
        let rows: [OpenConnection]
        switch scope {
        case .visible:
            rows = connections
        case .selected:
            rows = connections.filter {
                ConnectionTableRowID.connection($0) == selectedID
            }
        }
        return rows.map {
            "\($0.process)\t\($0.pid)\t\($0.user)\t\($0.transport)\t\($0.local)\t\($0.remote)\t\($0.state)\t\($0.exposure.title)"
        }.joined(separator: "\n")
    }
}

enum ConnectionsCopyScope: Equatable {
    case visible
    case selected
}

enum TrafficTableRow: Identifiable, Equatable {
    case group(ProcessTrafficGroup)
    case process(ProcessTrafficDelta)

    var id: String {
        switch self {
        case .group(let group): return "g|\(group.id)"
        case .process(let row): return ConnectionTableRowID.process(row)
        }
    }

    var process: ProcessTrafficDelta? {
        if case .process(let row) = self { return row }
        return nil
    }
}

/// Pure hierarchy and scope for the Traffic table. Rows without a usable
/// process name or PID are skipped and counted as unknown, not displayed as a
/// zero-rate process. History totals are kept in their own fields.
struct TrafficTablePresentation: Equatable {
    let rows: [ProcessTrafficDelta]
    let query: String
    let mode: TrafficGroupMode
    let expanded: Set<String>
    let selectedID: String?
    let appName: (Int) -> String?
    let rules: [ConnectionBlockRule]

    init(
        rows: [ProcessTrafficDelta], query: String, mode: TrafficGroupMode,
        expanded: Set<String>, selectedID: String?,
        rules: [ConnectionBlockRule],
        appName: @escaping (Int) -> String? = { _ in nil }
    ) {
        self.rows = rows
        self.query = query
        self.mode = mode
        self.expanded = expanded
        self.selectedID = selectedID
        self.rules = rules
        self.appName = appName
    }

    static func == (lhs: TrafficTablePresentation, rhs: TrafficTablePresentation) -> Bool {
        lhs.rows == rhs.rows && lhs.query == rhs.query && lhs.mode == rhs.mode
            && lhs.expanded == rhs.expanded && lhs.selectedID == rhs.selectedID
            && lhs.rules == rhs.rules
    }

    var usableRows: [ProcessTrafficDelta] {
        rows.filter {
            !$0.process.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.pid > 0
                && $0.process != "-"
        }
    }

    var unknownProcessRows: Int {
        rows.count - usableRows.count
    }

    var filtered: [ProcessTrafficDelta] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = usableRows
        guard !needle.isEmpty else { return source }
        return source.filter {
            $0.process.localizedCaseInsensitiveContains(needle)
                || String($0.pid).contains(needle)
        }
    }

    var groups: [ProcessTrafficGroup] {
        let source = filtered
        switch mode {
        case .application:
            return TrafficGrouping.byApplication(source, appName: appName)
        case .process:
            return TrafficGrouping.byProcess(source)
        }
    }

    var tableRows: [TrafficTableRow] {
        var result: [TrafficTableRow] = []
        for group in groups {
            result.append(.group(group))
            if expanded.contains(group.id) {
                result.append(contentsOf: group.rows.map(TrafficTableRow.process))
            }
        }
        return result
    }

    var selectedRowID: String? {
        guard let selectedID else { return nil }
        return tableRows.contains(where: { $0.id == selectedID }) ? selectedID : nil
    }

    var selectedProcess: ProcessTrafficDelta? {
        selectedRowID.flatMap { id in
            tableRows.first(where: { $0.id == id })?.process
        }
    }

    var matchingRows: [ProcessTrafficDelta] {
        rows.filter {
            ConnectionBlockRuleMatcher.matches(
                process: $0.process, pid: $0.pid, rules: rules)
        }
    }

    var summary: ConnectionsSummary {
        ConnectionsSummary(
            total: rows.count, visible: filtered.count,
            selected: selectedProcess == nil ? 0 : 1, unknown: unknownProcessRows,
            ruleMatched: matchingRows.count)
    }

    var totalReceived: Double {
        filtered.reduce(0) { $0 + $1.receivedBytesPerSecond }
    }

    var totalSent: Double {
        filtered.reduce(0) { $0 + $1.sentBytesPerSecond }
    }

    var scopeText: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return String(
                format: String(localized: "All processes · showing %lld of %lld"),
                filtered.count, rows.count)
        }
        return String(
            format: String(localized: "Filter “%@” · showing %lld of %lld"),
            trimmed, filtered.count, rows.count)
    }

    static func copyText(rows: [ProcessTrafficDelta], selectedID: String?, scope: ConnectionsCopyScope)
        -> String
    {
        let chosen: [ProcessTrafficDelta]
        switch scope {
        case .visible:
            chosen = rows
        case .selected:
            chosen = rows.filter { ConnectionTableRowID.process($0) == selectedID }
        }
        return chosen.map {
            "\($0.process)\t\($0.pid)\t\(ProcessTrafficFormat.bytes($0.receivedBytes))\t\(ProcessTrafficFormat.bytes($0.sentBytes))\t\(ProcessTrafficFormat.rate($0.receivedBytesPerSecond))\t\(ProcessTrafficFormat.rate($0.sentBytesPerSecond))"
        }.joined(separator: "\n")
    }
}

/// Opt-in state of Process Traffic and of the listener watcher.
enum CaptureActivityState: Equatable {
    case off
    case pending
    case active(lastSampleAt: Date)
    case failed(String)

    var title: String {
        switch self {
        case .off: return String(localized: "Off")
        case .pending: return String(localized: "Starting…")
        case .active: return String(localized: "Active")
        case .failed: return String(localized: "Failed")
        }
    }
}

struct TrafficCapturePresentation: Equatable {
    let enabled: Bool
    let isLoading: Bool
    let lastSampleAt: Date?
    let errorMessage: String?

    var state: CaptureActivityState {
        guard enabled else { return .off }
        if let errorMessage { return .failed(errorMessage) }
        if let lastSampleAt { return .active(lastSampleAt: lastSampleAt) }
        return isLoading ? .pending : .pending
    }
}

struct ListenerWatchPresentation: Equatable {
    let isWatching: Bool
    let isSampling: Bool
    let lastSampleAt: Date?
    let errorMessage: String?

    var state: CaptureActivityState {
        guard isWatching else { return .off }
        if let errorMessage { return .failed(errorMessage) }
        if let lastSampleAt { return .active(lastSampleAt: lastSampleAt) }
        return isSampling ? .pending : .pending
    }

    var sourceText: String {
        String(
            localized:
                "lsof is read-only and never asks for a password. macOS can hide sockets owned by other users, so the list may be partial."
        )
    }
}

/// Domain attribution with its source and uncertainty kept explicit.
struct DomainAttributionRow: Equatable {
    let app: String
    let domain: String
    let hits: Int
    let lastSeen: Date
    let source: DomainAttributionSource?
    let isUncertain: Bool
}

struct DomainAttributionPresentation: Equatable {
    let attribution: AppDomainAttribution
    let unknownEndpoints: Int

    var rows: [DomainAttributionRow] {
        attribution.apps.map { app, domains in
            let best =
                domains.max { left, right in
                    if left.value.hits != right.value.hits {
                        return left.value.hits < right.value.hits
                    }
                    return left.value.lastSeen < right.value.lastSeen
                }
            guard let best else {
                return DomainAttributionRow(
                    app: app, domain: "—", hits: 0, lastSeen: Date.distantPast, source: nil,
                    isUncertain: true)
            }
            return DomainAttributionRow(
                app: app, domain: best.key, hits: best.value.hits, lastSeen: best.value.lastSeen,
                source: best.value.source, isUncertain: best.value.source != .harHint)
        }
        .sorted { left, right in
            if left.hits != right.hits { return left.hits > right.hits }
            return left.app.localizedStandardCompare(right.app) == .orderedAscending
        }
    }

    var sourceSummary: String {
        String(
            format: String(localized: "%lld endpoints have no attributed name"),
            unknownEndpoints)
    }
}

/// Preview of the one action a rule can take before it is saved. A rule never
/// filters packets; the editor says so before Save, and after Save the list
/// still says Advisory.
struct RuleEditorPreview: Equatable {
    let scopeTitle: String
    let value: String
    let hint: String
    let templateTitle: String
    let templateDetail: String

    init(scope: BlockRuleScope, value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        scopeTitle = scope.title
        self.value = trimmed
        hint = scope.hint
        templateTitle = RuleEnforcement.advisory.title
        templateDetail = RuleEnforcement.advisory.summary
    }

    var isValid: Bool { !value.isEmpty }
}
