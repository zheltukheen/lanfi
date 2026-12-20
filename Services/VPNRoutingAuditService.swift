import Foundation

/// Reads VPN service state, interfaces, routes and resolvers without root and
/// without sending traffic. `route -n get` performs a local route lookup only.
enum VPNRoutingAuditService {
    static func run() async -> VPNRoutingReport {
        async let ncText = ShellOutput.run("/usr/sbin/scutil", ["--nc", "list"])
        async let nwiText = ShellOutput.run("/usr/sbin/scutil", ["--nwi"])
        async let dnsText = ShellOutput.run("/usr/sbin/scutil", ["--dns"])
        async let ifconfigText = ShellOutput.run("/sbin/ifconfig", ["-a"])
        async let routes4Text = ShellOutput.run("/usr/sbin/netstat", ["-rn", "-f", "inet"])
        async let routes6Text = ShellOutput.run("/usr/sbin/netstat", ["-rn", "-f", "inet6"])
        async let route4Text = ShellOutput.run("/sbin/route", ["-n", "get", "1.1.1.1"])
        async let route6Text = ShellOutput.run(
            "/sbin/route", ["-n", "get", "-inet6", "2606:4700:4700::1111"])
        let (nc, nwi, dns, ifconfig, routes4, routes6, route4, route6) = await (
            ncText, nwiText, dnsText, ifconfigText, routes4Text, routes6Text, route4Text, route6Text
        )
        let routes = VPNRouteTableParser.parse(routes4) + VPNRouteTableParser.parse(routes6)
        let publicRoute =
            RouteGetParser.parse(route4)
            ?? RouteGetParser.parse(route6)
        return VPNRoutingAuditAnalyzer.report(
            services: NCServiceParser.parse(nc),
            networkInfo: NetworkInfoParser.parse(nwi),
            tunnels: TunnelInterfaceParser.parse(ifconfig),
            routes: routes,
            resolvers: SplitDNSParser.parse(dns),
            publicRoute: publicRoute)
    }
}
