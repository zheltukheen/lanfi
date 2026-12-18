import Foundation

/// Serializes active network probes and bounds how many run at once. The MCP
/// server handles requests concurrently, so this actor is the single gate.
actor MCPProbeGate {
    static let shared = MCPProbeGate()

    private static let serialTools: Set<String> = [
        "lanfi_traceroute", "lanfi_mtr", "lanfi_port_scan", "lanfi_path_check",
        "lanfi_lan_scan", "lanfi_isolation", "lanfi_iperf3", "lanfi_speed_test",
    ]

    private static let probeTools: Set<String> = serialTools.union([
        "lanfi_ping", "lanfi_dns", "lanfi_dns_propagation", "lanfi_whois", "lanfi_geoip",
        "lanfi_tls", "lanfi_captive_portal", "lanfi_tls_interception", "lanfi_ipv6_reality",
        "lanfi_proxy_audit", "lanfi_router_services", "lanfi_bonjour_services",
        "lanfi_tcpip_stack", "lanfi_open_connections",
    ])

    private var active: Set<String> = []
    private var totalActive = 0
    private let maxTotal = 4

    /// Returns an actionable error when the probe cannot start now, or nil
    /// when the caller owns a slot and must call `release`.
    func acquire(_ name: String) -> String? {
        guard Self.probeTools.contains(name) else { return nil }
        if Self.serialTools.contains(name), active.contains(name) {
            return "Probe busy: \(name) is already running. Wait for it to finish and try again."
        }
        if totalActive >= maxTotal {
            return "Probe capacity busy: \(totalActive) probes are running. Retry in a few seconds."
        }
        active.insert(name)
        totalActive += 1
        return nil
    }

    func release(_ name: String) {
        guard Self.probeTools.contains(name) else { return }
        if active.remove(name) != nil {
            totalActive -= 1
        }
    }
}

enum MCPOutputBudget {
    static let maxBytes = 24_000

    /// Caps a tool result to `maxBytes` UTF-8 bytes without splitting a
    /// character and appends an honest truncation marker.
    static func cap(_ text: String) -> String {
        let total = text.utf8.count
        guard total > maxBytes else { return text }
        let markerReserve = 180
        let limit = max(0, maxBytes - markerReserve)
        var result = ""
        var used = 0
        for character in text {
            let piece = String(character)
            let size = piece.utf8.count
            if used + size > limit { break }
            result.append(character)
            used += size
        }
        return result
            + "\n[truncated: showing \(used) of \(total) bytes. Narrow the request or use a limit/path argument.]"
    }
}
