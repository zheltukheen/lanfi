import Foundation

/// Reads the accepted DHCP reply on one interface with `ipconfig getpacket`,
/// the effective resolver list with `scutil --dns`, and the manual DNS setting
/// for the service that owns the interface. All commands are read-only.
enum DHCPConfigurationAuditService {
    static func run(interface: String) async -> DHCPConfigurationAuditReport {
        async let packetOutput = ShellOutput.run("/usr/sbin/ipconfig", ["getpacket", interface])
        async let dnsOutput = ShellOutput.run("/usr/sbin/scutil", ["--dns"])
        async let portsOutput = ShellOutput.run("/usr/sbin/networksetup", ["-listallhardwareports"])
        let (packet, dnsText, ports) = await (packetOutput, dnsOutput, portsOutput)
        let snapshot = DHCPPacketParser.parse(packet, interface: interface)
        let resolvers = SCUtilDNSParser.parse(dnsText)

        var manualDNS: [String] = []
        if let service = serviceName(for: interface, in: ports) {
            let manual = await ShellOutput.run(
                "/usr/sbin/networksetup", ["-getdnsservers", service])
            manualDNS = ManualDNSParser.parse(manual)
        }
        return DHCPConfigurationAuditAnalyzer.report(
            snapshot: snapshot, interface: interface, resolvers: resolvers, manualDNS: manualDNS)
    }

    /// Maps a device name such as `en0` to its hardware port name such as `Wi-Fi`
    /// from `networksetup -listallhardwareports` output.
    static func serviceName(for interface: String, in text: String) -> String? {
        var port: String? = nil
        var device: String? = nil
        func flush() -> String? {
            defer {
                port = nil
                device = nil
            }
            guard let port, let device,
                device.caseInsensitiveCompare(interface) == .orderedSame
            else { return nil }
            return port
        }
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Hardware Port:") {
                if let found = flush() { return found }
                port = String(trimmed.dropFirst("Hardware Port:".count))
                    .trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Device:") {
                device = String(trimmed.dropFirst("Device:".count))
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return flush()
    }
}
