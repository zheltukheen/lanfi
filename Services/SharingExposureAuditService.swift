import Foundation

/// Reads AirDrop discoverability, the Screen Sharing and File Sharing launchd
/// jobs, the Internet Sharing NAT file and the IP forwarding sysctls.
/// Read-only and root-free.
enum SharingExposureAuditService {
    static func run() async -> SharingExposureReport {
        async let airDropText = ShellOutput.run(
            "/usr/bin/defaults", ["read", "com.apple.sharingd", "DiscoverableMode"])
        async let screenPrint = ShellOutput.run(
            "/bin/launchctl", ["print", "system/com.apple.screensharing"])
        async let smbPrint = ShellOutput.run(
            "/bin/launchctl", ["print", "system/com.apple.smbd"])
        async let disabledText = ShellOutput.run(
            "/bin/launchctl", ["print-disabled", "system"])
        async let sysctlText = ShellOutput.run(
            "/usr/sbin/sysctl", ["net.inet.ip.forwarding", "net.inet6.ip6.forwarding"])
        async let bridgeText = ShellOutput.run("/sbin/ifconfig", ["bridge100"])
        async let natText = ShellOutput.run(
            "/usr/bin/plutil", ["-p", "/Library/Preferences/SystemConfiguration/com.apple.nat"])

        let airDrop = AirDropMode.parse(await airDropText)
        let disabled = await disabledText
        let screenState = SharingJobState.parse(
            printOutput: await screenPrint, disabledOutput: disabled,
            label: "com.apple.screensharing")
        let smbState = SharingJobState.parse(
            printOutput: await smbPrint, disabledOutput: disabled, label: "com.apple.smbd")
        let sysctl = await sysctlText
        let ipForwarding = IPForwardingParser.parse(sysctl)
        let ipv6Forwarding = IPv6ForwardingParser.parse(sysctl)
        let bridge = (await bridgeText).trimmingCharacters(in: .whitespacesAndNewlines)
        let bridgeUp = !bridge.isEmpty && bridge.contains("flags=")
        let natEnabled = InternetSharingNATParser.parse(await natText)

        return SharingExposureAnalyzer.report(
            airDrop: airDrop, screenSharing: screenState, fileSharing: smbState,
            ipForwarding: ipForwarding, ipv6Forwarding: ipv6Forwarding,
            sharingBridgeUp: bridgeUp, natEnabled: natEnabled)
    }
}

enum IPv6ForwardingParser {
    static func parse(_ text: String) -> Bool? {
        guard
            let regex = try? NSRegularExpression(
                pattern: #"net\.inet6\.ip6\.forwarding:\s*([01])"#)
        else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
            match.numberOfRanges > 1,
            let capture = Range(match.range(at: 1), in: text)
        else { return nil }
        return text[capture] == "1"
    }
}
