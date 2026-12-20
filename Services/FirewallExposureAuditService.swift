import Foundation

/// Reads the Application Firewall, its settings, TCP listeners and the Remote
/// Login launchd job. Every command is read-only and runs without root.
enum FirewallExposureAuditService {
    static func run() async -> FirewallExposureReport {
        let fw = "/usr/libexec/ApplicationFirewall/socketfilterfw"
        async let globalText = ShellOutput.run(fw, ["--getglobalstate"])
        async let blockText = ShellOutput.run(fw, ["--getblockall"])
        async let stealthText = ShellOutput.run(fw, ["--getstealthmode"])
        async let signedText = ShellOutput.run(fw, ["--getallowsigned"])
        async let profilerText = ShellOutput.run(
            "/usr/sbin/system_profiler", ["SPFirewallDataType", "-json"])
        async let listenersText = ShellOutput.run("/usr/sbin/netstat", ["-anv", "-p", "tcp"])
        async let sshText = ShellOutput.run(
            "/bin/launchctl", ["print", "system/com.openssh.sshd"])
        let (global, block, stealth, signed, profiler, listeners, ssh) = await (
            globalText, blockText, stealthText, signedText, profilerText, listenersText, sshText
        )

        let profilerSnapshot = FirewallSystemProfilerParser.parse(profiler)
        let state =
            SocketFilterFirewallParser.parseGlobalState(global)
            ?? profilerSnapshot?.state
            ?? .undetermined
        let blockAll = SocketFilterFirewallParser.parseBlockAll(block)
        let stealthMode =
            SocketFilterFirewallParser.parseStealth(stealth)
            ?? profilerSnapshot?.stealth
        let allowSigned = SocketFilterFirewallParser.parseAllowSigned(signed)
        let parsedListeners = TCPListenerParser.parse(listeners)
        let remoteLogin = SSHLaunchdParser.parse(ssh)

        return FirewallExposureAnalyzer.report(
            state: state,
            blockAll: blockAll,
            stealth: stealthMode,
            allowBuiltin: allowSigned.builtin,
            allowDownloaded: allowSigned.downloaded,
            listeners: parsedListeners,
            remoteLoginLoaded: remoteLogin)
    }
}
