import Foundation

/// What one scan from this Mac can say about client isolation. It is measured
/// from the client side, which is the side that matters: an AP setting says
/// what should happen, a probe says what does.
struct GuestIsolationReport: Equatable {
    enum Verdict: String, Equatable {
        /// No other client answered, so isolation may be on.
        case isolated
        /// At least one other client answered this Mac.
        case reachable
        /// The ARP table was empty, so a quiet result proves nothing.
        case unknown
    }

    let verdict: Verdict
    let subnet: String
    let peerCount: Int
    /// Peers that advertise a Bonjour service, so multicast gets through.
    let multicastPeerCount: Int
    /// Peers with at least one open TCP port and the ports themselves.
    let openPortPeers: [(ip: String, ports: [UInt16])]

    static func == (lhs: GuestIsolationReport, rhs: GuestIsolationReport) -> Bool {
        lhs.verdict == rhs.verdict && lhs.subnet == rhs.subnet && lhs.peerCount == rhs.peerCount
            && lhs.multicastPeerCount == rhs.multicastPeerCount
            && lhs.openPortPeers.map(\.ip) == rhs.openPortPeers.map(\.ip)
            && lhs.openPortPeers.map(\.ports) == rhs.openPortPeers.map(\.ports)
    }
}

enum GuestIsolationAudit {

    /// Reads one LAN scan. A device counts as a peer only when it is not this Mac
    /// and not the gateway: the gateway always answers, and this Mac always
    /// answers itself.
    static func evaluate(scan: LANScanResult) -> GuestIsolationReport {
        let peers = scan.devices.filter { !$0.isGateway && !$0.isThisMac }
        let multicast = peers.filter { !$0.services.isEmpty }
        let ports =
            peers
            .filter { !$0.openPorts.isEmpty }
            .map { (ip: $0.ip, ports: $0.openPorts.sorted()) }

        let verdict: GuestIsolationReport.Verdict
        if scan.localNetworkAccessLikelyDenied {
            verdict = .unknown
        } else if peers.isEmpty {
            verdict = .isolated
        } else {
            verdict = .reachable
        }

        return GuestIsolationReport(
            verdict: verdict,
            subnet: scan.subnet,
            peerCount: peers.count,
            multicastPeerCount: multicast.count,
            openPortPeers: ports)
    }
}
