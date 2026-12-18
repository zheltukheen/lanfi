import Foundation
import SystemConfiguration

/// Takes two unprivileged `netstat` snapshots a few seconds apart. TCP stats
/// are not read: macOS zeroes them for non-root processes, so showing them
/// would turn "not permitted" into a false healthy reading.
enum TCPIPStackAuditService {
    static func run(interval: TimeInterval = 5) async -> TCPIPStackAuditReport {
        let name = await defaultInterface()
        let baseline = await capture(interfaceName: name)
        try? await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
        let current = await capture(interfaceName: name)
        return TCPIPStackAuditAnalyzer.report(baseline: baseline, current: current)
    }

    private static func capture(interfaceName: String?) async -> TCPIPStackSnapshot {
        async let ipText = ShellOutput.run("/usr/sbin/netstat", ["-s", "-p", "ip"])
        async let ip6Text = ShellOutput.run("/usr/sbin/netstat", ["-s", "-p", "ip6"])
        async let udpText = ShellOutput.run("/usr/sbin/netstat", ["-s", "-p", "udp"])
        async let icmp6Text = ShellOutput.run("/usr/sbin/netstat", ["-s", "-p", "icmp6"])
        async let interfaceText = ShellOutput.run(
            "/usr/sbin/netstat", ["-i", "-b", "-d", "-I", interfaceName ?? ""])
        async let mbufText = ShellOutput.run("/usr/sbin/netstat", ["-m"])

        let ip = NetstatProtocolParser.parse(await ipText, expectedSection: "ip") ?? [:]
        let ip6 = NetstatProtocolParser.parse(await ip6Text, expectedSection: "ip6") ?? [:]
        let udp = NetstatProtocolParser.parse(await udpText, expectedSection: "udp") ?? [:]
        let icmp6 = NetstatProtocolParser.parse(await icmp6Text, expectedSection: "icmp6") ?? [:]
        let interface = interfaceName == nil ? nil : NetstatInterfaceParser.parse(await interfaceText)
        let mbuf = NetstatMbufParser.parse(await mbufText)
        return TCPIPStackSnapshot(
            capturedAt: Date(), ip: ip, ip6: ip6, udp: udp, icmp6: icmp6, interface: interface,
            mbuf: mbuf)
    }

    private static func defaultInterface() async -> String? {
        if let store = SCDynamicStoreCreate(nil, "LanFi" as CFString, nil, nil),
            let value = SCDynamicStoreCopyValue(
                store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
            let name = value["PrimaryInterface"] as? String, !name.isEmpty
        {
            return name
        }
        let route = await ShellOutput.run("/sbin/route", ["-n", "get", "default"])
        for line in route.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("interface:") {
                let name = trimmed.dropFirst("interface:".count).trimmingCharacters(
                    in: .whitespaces)
                if !name.isEmpty { return name }
            }
        }
        return nil
    }
}
