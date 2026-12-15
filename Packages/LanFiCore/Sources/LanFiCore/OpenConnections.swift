import Foundation

/// P1.8: one row from `lsof -nP -iTCP`, parsed without shell interpretation.
public struct OpenConnection: Identifiable, Equatable, Sendable {
    public let id: String
    public let process: String
    public let pid: Int
    public let user: String
    public let protocolName: String
    /// `TCP` or `UDP`, from lsof's NODE column.
    public let transport: String
    public let local: String
    public let remote: String
    public let state: String

    public init(
        id: String, process: String, pid: Int, user: String, protocolName: String,
        transport: String, local: String, remote: String, state: String
    ) {
        self.id = id
        self.process = process
        self.pid = pid
        self.user = user
        self.protocolName = protocolName
        self.transport = transport
        self.local = local
        self.remote = remote
        self.state = state
    }

    public var isListening: Bool { state == "LISTEN" }
    public var isUDP: Bool { transport == "UDP" }
    /// A TCP listener, or an unconnected UDP socket with a concrete local
    /// port. `lsof -iUDP` lists every outbound QUIC/DNS socket too, and those
    /// are not listening services; `*:*` cannot accept anything at all.
    public var isListener: Bool {
        if isListening { return true }
        guard isUDP, remote == "—" else { return false }
        return localPort != nil
    }
    /// What the local endpoint exposes: loopback only or reachable from the LAN.
    public var exposure: SocketExposure { SocketExposureClassifier.classify(local: local) }

    /// One tab-separated line, used by copy actions and context menus.
    public var contextText: String {
        [process, String(pid), user, protocolName, local, remote, state]
            .joined(separator: "\t")
    }
    public var remoteHost: String {
        guard let colon = remote.lastIndex(of: ":") else { return remote }
        return String(remote[..<colon])
    }

    /// Port of an `lsof` endpoint such as `10.0.0.2:52211`, `[::1]:443` or
    /// `*:22`. Returns nil for the `—` placeholder.
    public var localPort: String? { Self.port(of: local) }
    public var remotePort: String? { Self.port(of: remote) }

    public static func port(of endpoint: String) -> String? {
        guard endpoint != "—", let colon = endpoint.lastIndex(of: ":") else { return nil }
        let port = endpoint[endpoint.index(after: colon)...]
        return port.isEmpty || port == "*" ? nil : String(port)
    }
}

public enum OpenConnectionsParser {
    /// Parses the default `lsof` column layout:
    /// COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME.
    public static func parse(_ output: String) -> [OpenConnection] {
        var result: [OpenConnection] = []
        for line in output.split(whereSeparator: \.isNewline).dropFirst() {
            let columns = line.split(
                maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard columns.count >= 9,
                let pid = Int(columns[1])
            else { continue }
            let process = String(columns[0])
            let user = String(columns[2])
            let type = String(columns[4])
            let rawName = String(columns[8])

            var name = rawName
            var state = ""
            if let open = name.lastIndex(of: "("), name.hasSuffix(")") {
                state = String(name[name.index(after: open)..<name.index(before: name.endIndex)])
                name = String(name[..<open]).trimmingCharacters(in: .whitespaces)
            }
            let endpoints = name.components(separatedBy: "->")
            let local = endpoints.first ?? name
            let remote = endpoints.count > 1 ? endpoints[1] : ""
            guard type.contains("IPv") else { continue }
            let transport = String(columns[7]).uppercased()
            result.append(
                OpenConnection(
                    id: "\(pid)|\(transport)|\(local)|\(remote)|\(state)",
                    process: process,
                    pid: pid,
                    user: user,
                    protocolName: type,
                    transport: transport,
                    local: local,
                    remote: remote.isEmpty ? "—" : remote,
                    state: state.isEmpty ? "—" : state))
        }
        return result.sorted {
            if $0.process != $1.process {
                return $0.process.localizedStandardCompare($1.process) == .orderedAscending
            }
            return $0.pid < $1.pid
        }
    }

    /// Groups the list by process for the summary cards.
    public static func byProcess(_ connections: [OpenConnection]) -> [(process: String, count: Int)] {
        var counts: [String: Int] = [:]
        for connection in connections {
            counts[connection.process, default: 0] += 1
        }
        return counts.map { (process: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.process.localizedStandardCompare(rhs.process) == .orderedAscending
            }
    }
}

/// Where a listening socket can be reached from.
///
/// LanFi deliberately says "LAN-reachable", not "public": without a router
/// table or a packet filter it cannot know whether the port is forwarded.
public enum SocketExposure: String, CaseIterable, Equatable, Sendable {
    case loopback
    case allInterfaces
    case specificAddress
    case unknown

    public var isLANReachable: Bool { self == .allInterfaces || self == .specificAddress }
}

public enum SocketExposureClassifier {
    /// Classifies `lsof`'s local endpoint (`*:5353`, `127.0.0.1:5000`,
    /// `[::1]:80`, `192.168.1.4:8000`).
    public static func classify(local: String) -> SocketExposure {
        guard let host = host(of: local) else { return .unknown }
        // `*:*` has no port, so nothing can connect to it. It is not a
        // listener and must not be labelled "All interfaces".
        if OpenConnection.port(of: local) == nil { return .unknown }
        if host == "*" || host == "0.0.0.0" || host == "::" { return .allInterfaces }
        if host == "localhost" || host == "::1" || host.hasPrefix("127.") { return .loopback }
        return .specificAddress
    }

    /// Splits the host from `host:port`, `[v6]:port` and the wildcard `*:port`.
    public static func host(of local: String) -> String? {
        guard let colon = local.lastIndex(of: ":") else { return nil }
        var host = String(local[..<colon])
        if host.hasPrefix("[") && host.hasSuffix("]") {
            host.removeFirst()
            host.removeLast()
        }
        return host.isEmpty ? nil : host
    }
}
