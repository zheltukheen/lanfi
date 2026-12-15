import Foundation
import LanFiCore

extension SocketExposure {
    var title: String {
        switch self {
        case .loopback: return String(localized: "Local only")
        case .allInterfaces: return String(localized: "All interfaces")
        case .specificAddress: return String(localized: "LAN-reachable")
        case .unknown: return String(localized: "Unknown")
        }
    }

    var detail: String {
        switch self {
        case .loopback: return String(localized: "Bound to loopback; other devices cannot connect.")
        case .allInterfaces: return String(localized: "Answers on every interface, including the LAN.")
        case .specificAddress: return String(localized: "Bound to one address on this Mac.")
        case .unknown: return String(localized: "The local endpoint could not be parsed.")
        }
    }
}

enum OpenConnectionsService {
    /// Read-only `lsof`; no shell, no network requests of our own. Some rows
    /// for other users need root, so the list is honest about being partial.
    ///
    /// The TCP pass stays the fast default; `includeUDP` adds the UDP sockets
    /// that can answer clients without ever appearing in a TCP listener list.
    static func fetch(includeListeners: Bool, includeUDP: Bool = false)
        async throws -> [OpenConnection]
    {
        try await Task.detached(priority: .userInitiated) {
            var arguments = ["-nP", "-iTCP"]
            if !includeListeners {
                arguments.append("-sTCP:ESTABLISHED")
            }
            if includeUDP {
                arguments.append("-iUDP")
            }
            let result = try ChildProcessIO.run("/usr/sbin/lsof", arguments)
            return OpenConnectionsParser.parse(result.text)
        }.value
    }
}
