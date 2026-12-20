import Foundation

/// Reads the DHCP lease (option 162), queries the local resolver for
/// `_dns.resolver.arpa` (DDR) and checks `scutil --dns` for a loopback
/// nameserver. Read-only and root-free.
enum EncryptedDNSAuditService {
    static func run() async -> EncryptedDNSReport {
        async let nwiText = ShellOutput.run("/usr/sbin/scutil", ["--nwi"])
        async let dnsText = ShellOutput.run("/usr/sbin/scutil", ["--dns"])
        let nwi = await nwiText
        let dns = await dnsText
        let loopback = LocalResolverProbe.loopbackNameserver(dns)
        let interface = LocalResolverProbe.physicalInterface(nwi)

        let packet: String
        if let interface {
            packet = await ShellOutput.run("/usr/sbin/ipconfig", ["getpacket", interface])
        } else {
            packet = ""
        }
        let parsed = DHCPEncryptedDNSParser.parse(packet)
        let server = parsed.dnsServer
        var ddr: DDRProbeResult = .notQueried
        if let server, let interface, !packet.isEmpty {
            // Query only the resolver that the lease advertised, never a public one.
            let normalized = server.hasPrefix("127.") || server == "::1" ? nil : server
            if let normalized {
                let query = await ShellOutput.run(
                    "/usr/bin/dig",
                    [
                        "@\(normalized)", "_dns.resolver.arpa", "TYPE64", "+time=3", "+tries=1",
                        "+noall", "+comments", "+answer",
                    ])
                ddr = DDRResponseParser.parse(query)
            } else {
                ddr = .notMeasurable
            }
            _ = interface
        }
        return EncryptedDNSAnalyzer.report(
            interface: interface, packet: packet, dnsServer: server, ddr: ddr,
            loopbackNameserver: loopback)
    }
}
