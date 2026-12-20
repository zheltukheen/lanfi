import Foundation

/// Reads `scutil --dns` and the default route and checks resolver order,
/// reachability and duplicate nameservers. Read-only; no DNS query is sent.
enum ResolverHealthAuditService {
    static func run() async -> ResolverHealthReport {
        async let dnsText = ShellOutput.run("/usr/sbin/scutil", ["--dns"])
        async let routeText = ShellOutput.run("/sbin/route", ["-n", "get", "default"])
        let dns = await dnsText
        let defaultInterface = DefaultRouteParser.interface(await routeText)
        let blocks = ScutilDNSParser.parse(dns)
        let trimmed = dns.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: [ScutilDNSResolverBlock]? =
            blocks.isEmpty && !trimmed.isEmpty && trimmed.contains("resolver #") ? nil : blocks
        return ResolverHealthAnalyzer.report(
            blocks: parsed, defaultInterface: defaultInterface)
    }
}
