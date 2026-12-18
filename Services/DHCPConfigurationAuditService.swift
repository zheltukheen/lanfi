import Foundation

/// Reads the accepted DHCP reply on one interface with `ipconfig getpacket`.
/// The command is read-only and needs no root.
enum DHCPConfigurationAuditService {
    static func run(interface: String) async -> DHCPConfigurationAuditReport {
        let output = await ShellOutput.run("/usr/sbin/ipconfig", ["getpacket", interface])
        let snapshot = DHCPPacketParser.parse(output, interface: interface)
        return DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: interface)
    }
}
