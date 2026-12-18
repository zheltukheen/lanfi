import Foundation

/// Reads the kernel ARP and NDP tables without root. No packets are sent.
enum NeighborTableAuditService {
    static func run() async -> NeighborTableAuditReport {
        async let arpText = ShellOutput.run("/usr/sbin/arp", ["-an"])
        async let ndpText = ShellOutput.run("/usr/sbin/ndp", ["-an"])
        let (arp, ndp) = await (arpText, ndpText)
        let ipv4 = ARPTableParser.parse(arp)
        let ipv6 = NDPTableParser.parse(ndp)
        return NeighborTableAuditAnalyzer.report(ipv4: ipv4, ipv6: ipv6)
    }
}
