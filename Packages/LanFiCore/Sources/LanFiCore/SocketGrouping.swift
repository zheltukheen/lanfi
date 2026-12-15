import Foundation

/// One local socket with every connection that shares it. `lsof` reports each
/// established session separately, so this is how a busy listener collapses
/// into one expandable row.
public struct ConnectionSocketGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let local: String
    /// Application name when the group spans several helper processes.
    public var title: String? = nil
    public let connections: [OpenConnection]

    public init(id: String, local: String, title: String? = nil, connections: [OpenConnection]) {
        self.id = id
        self.local = local
        self.title = title
        self.connections = connections
    }

    public var processes: [String] {
        Array(Set(connections.map(\.process))).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
    }

    public var displayProcess: String { title ?? processes.joined(separator: ", ") }

    public var listeningCount: Int { connections.filter(\.isListening).count }

    public var stateSummary: String {
        let states = Array(Set(connections.map(\.state))).sorted()
        return states.joined(separator: ", ")
    }

    public var remoteCount: Int {
        Set(connections.map(\.remote).filter { $0 != "—" }).count
    }
}

public enum ConnectionGrouping {
    public static func bySocket(_ connections: [OpenConnection]) -> [ConnectionSocketGroup] {
        Dictionary(grouping: connections, by: \.local)
            .map { local, rows in
                ConnectionSocketGroup(
                    id: local,
                    local: local,
                    connections: rows.sorted {
                        $0.pid == $1.pid
                            ? $0.remote.localizedStandardCompare($1.remote) == .orderedAscending
                            : $0.pid < $1.pid
                    })
            }
            .sorted {
                $0.connections.count == $1.connections.count
                    ? $0.local.localizedStandardCompare($1.local) == .orderedAscending
                    : $0.connections.count > $1.connections.count
            }
    }

    /// Groups by the owning application rather than the executable, so helpers,
    /// renderers and helper XPC processes of one app share a row instead of
    /// appearing as several "applications" in the list.
    public static func byApplication(
        _ connections: [OpenConnection], appName: (Int) -> String?
    ) -> [ConnectionSocketGroup] {
        Dictionary(grouping: connections) { appName($0.pid) ?? $0.process }
            .map { name, rows in
                ConnectionSocketGroup(
                    id: "app|\(name)",
                    local: rows.first?.local ?? "—",
                    title: name,
                    connections: rows.sorted {
                        $0.local.localizedStandardCompare($1.local) == .orderedAscending
                    })
            }
            .sorted {
                let left = $0.connections.count
                let right = $1.connections.count
                return left == right
                    ? $0.displayProcess.localizedStandardCompare($1.displayProcess)
                        == .orderedAscending
                    : left > right
            }
    }

    public static func byProcess(_ connections: [OpenConnection]) -> [ConnectionSocketGroup] {
        Dictionary(grouping: connections, by: { "\($0.process)|\($0.pid)" })
            .map { key, rows in
                ConnectionSocketGroup(
                    id: key,
                    local: rows.first?.local ?? "—",
                    connections: rows.sorted {
                        $0.local.localizedStandardCompare($1.local) == .orderedAscending
                    })
            }
            .sorted {
                let left = $0.connections.first
                let right = $1.connections.first
                return (left?.process ?? "").localizedStandardCompare(right?.process ?? "")
                    == .orderedAscending
            }
    }
}

public struct ProcessTrafficGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let rows: [ProcessTrafficDelta]

    public init(id: String, name: String, rows: [ProcessTrafficDelta]) {
        self.id = id
        self.name = name
        self.rows = rows
    }

    public var receivedBytesPerSecond: Double {
        rows.reduce(0) { $0 + $1.receivedBytesPerSecond }
    }
    public var sentBytesPerSecond: Double {
        rows.reduce(0) { $0 + $1.sentBytesPerSecond }
    }
    public var totalBytes: UInt64 { rows.reduce(0) { $0 + $1.totalBytes } }
}

public enum TrafficGrouping {
    /// App names collapse helpers under the same bundle display name.
    public static func byApplication(
        _ rows: [ProcessTrafficDelta], appName: (Int) -> String?
    ) -> [ProcessTrafficGroup] {
        Dictionary(grouping: rows) { appName($0.pid) ?? $0.process }
            .map { name, members in
                ProcessTrafficGroup(
                    id: "app|\(name)",
                    name: name,
                    rows: members.sorted {
                        $0.totalBytesPerSecond > $1.totalBytesPerSecond
                    })
            }
            .sorted {
                $0.receivedBytesPerSecond + $0.sentBytesPerSecond
                    > $1.receivedBytesPerSecond + $1.sentBytesPerSecond
            }
    }

    /// Process names keep helpers separate while still grouping multiple PIDs.
    public static func byProcess(_ rows: [ProcessTrafficDelta]) -> [ProcessTrafficGroup] {
        Dictionary(grouping: rows, by: \.process)
            .map { name, members in
                ProcessTrafficGroup(
                    id: "process|\(name)",
                    name: name,
                    rows: members.sorted { $0.pid < $1.pid })
            }
            .sorted {
                $0.receivedBytesPerSecond + $0.sentBytesPerSecond
                    > $1.receivedBytesPerSecond + $1.sentBytesPerSecond
            }
    }
}
