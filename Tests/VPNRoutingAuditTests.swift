import XCTest

final class VPNRoutingAuditTests: XCTestCase {
    func testNCServiceParserReadsConnectedDisconnectedAndInvalid() {
        let text = """
            Available network connection services in the current set (*=enabled):
            * (Connected)      940C2D07-8CF4-492C-A7DE-DD50C337149F PPP      "My_L2TP_VPN"   [PPP:L2TP]
            * (Disconnected)   F618B796-5DA3-471C-93DE-7C8CBACF03AA IPSec    "my first VPN"  [IPSec]
             (Invalid)        11111111-2222-3333-4444-555555555555 VPN (IKEv2) "Off VPN"     [VPN:IKEv2]
            """
        let services = NCServiceParser.parse(text)
        XCTAssertEqual(services.count, 3)
        XCTAssertTrue(services[0].isConnected)
        XCTAssertEqual(services[0].name, "My_L2TP_VPN")
        XCTAssertEqual(services[0].type, "PPP:L2TP")
        XCTAssertEqual(services[1].name, "my first VPN")
        XCTAssertFalse(services[1].isConnected)
        XCTAssertFalse(services[2].enabled)
        XCTAssertEqual(services[2].status, "Invalid")
    }

    func testNetworkInfoParserReadsOrderAndVPNServerHint() {
        let text = """
            Network information

            IPv4 network interface information
               utun0 : flags      : 0x7 (IPv4,IPv6,DNS)
                       address    : 10.0.3.166
                       VPN server : 127.0.0.1
                       reach      : 0x00000003 (Reachable,Transient Connection)
                 en0 : flags      : 0x5 (IPv4,DNS)
                       address    : 192.168.1.20

               REACH : flags 0x00000003 (Reachable,Transient Connection)

            Network interfaces: utun0 en0
            """
        let info = NetworkInfoParser.parse(text)
        XCTAssertEqual(info.interfaceOrder, ["utun0", "en0"])
        XCTAssertEqual(info.ipv4Primary, "utun0")
        XCTAssertTrue(info.hasVPNServerHint)
    }

    func testTunnelParserKeepsActiveTunnelAndExcludesSystemPseudoDevices() {
        let text = """
            utun6: flags=8051<UP,POINTOPOINT,RUNNING,MULTICAST> mtu 1280
                inet 100.113.229.108 --> 100.113.229.108 netmask 0xffffffff
                inet6 fe80::9874:2f39:3816:7a73%utun6 prefixlen 64 scopeid 0x20
                inet6 fd7a:115c:a1e0::c001:e56d prefixlen 48
            gif0: flags=8010<POINTOPOINT,MULTICAST> mtu 1280
            stf0: flags=0<> mtu 1280
            awdl0: flags=8843<UP,BROADCAST,RUNNING,SIMPLEX,MULTICAST> mtu 1452
            utun0: flags=8051<UP,POINTOPOINT,RUNNING,MULTICAST> mtu 1380
                inet6 fe80::1%utun0 prefixlen 64 scopeid 0x20
            """
        let tunnels = TunnelInterfaceParser.parse(text)
        XCTAssertEqual(tunnels.map(\.name), ["utun6"])
        XCTAssertEqual(tunnels.first?.addresses, ["100.113.229.108", "fd7a:115c:a1e0::c001:e56d"])
    }

    func testVPNRouteTableParserAndShadowDefaultDetection() {
        let text = """
            Routing tables

            Internet:
            Destination        Gateway            Flags               Netif Expire
            default            192.168.20.1       UGScg                 en1
            default            link#23            UCSIg               utun5
            0/1                link#23            UCSIg               utun5
            128.0/1            link#23            UCSIg               utun5
            192.168.20/23      link#15            UCS                en1
            192.168.20.1       48:3a:2:1:2:3      UHLWIir             en1   1185
            """
        let routes = VPNRouteTableParser.parse(text)
        XCTAssertTrue(
            routes.contains {
                $0.destination == "0/1" && $0.interface == "utun5" && $0.flags == "UCSIg"
            })
        XCTAssertFalse(
            routes.contains {
                $0.gateway == "48:3a:2:1:2:3" && $0.interface == "en1" && $0.flags == "UHLWIir"
                    && $0.destination == "default"
            })
        let tunnel = TunnelInterfaceInfo(
            name: "utun5", addresses: ["100.64.0.2"], flags: ["UP", "RUNNING", "POINTOPOINT"])
        let report = VPNRoutingAuditAnalyzer.report(tunnels: [tunnel], routes: routes)
        XCTAssertTrue(report.findings.contains { $0.kind == .fullTunnel })
        XCTAssertFalse(report.findings.contains { $0.kind == .noTunnel })
    }

    func testSplitRoutingDoesNotClaimFullTunnel() {
        let routes = VPNRouteTableParser.parse(
            """
            default 192.168.1.1 UGScg en0
            10/8 link#12 UCS utun4
            192.168/16 link#12 UCS utun4
            """)
        let tunnel = TunnelInterfaceInfo(
            name: "utun4", addresses: ["10.0.0.2"], flags: ["UP", "RUNNING", "POINTOPOINT"])
        let report = VPNRoutingAuditAnalyzer.report(tunnels: [tunnel], routes: routes)
        XCTAssertTrue(report.findings.contains { $0.kind == .splitRouting })
        XCTAssertFalse(report.findings.contains { $0.kind == .fullTunnel })
    }

    func testSplitDNSParserSeparatesSupplementalScopedAndMDNSNoise() {
        let text = """
            DNS configuration

            resolver #1
              search domain[0] : lan
              nameserver[0] : 192.168.1.1
              if_index : 13 (en0)
              flags    : Request A records

            resolver #2
              domain   : corp.example.com
              nameserver[0] : 10.8.0.53
              flags    : Supplemental, Request A records

            resolver #3
              domain   : local
              options  : mdns
              nameserver[0] : 224.0.0.251
              flags    : Request A records

            DNS configuration (for scoped queries)

            resolver #1
              nameserver[0] : 10.8.0.53
              if_index : 20 (utun2)
              flags    : Scoped, Request A records
            """
        let resolvers = SplitDNSParser.parse(text)
        XCTAssertFalse(resolvers.contains { $0.domain == "local" })
        let supplemental = resolvers.first { $0.domain == "corp.example.com" }
        XCTAssertEqual(supplemental?.isSupplemental, true)
        XCTAssertEqual(supplemental?.nameservers, ["10.8.0.53"])
        let scoped = resolvers.first { $0.section == "scoped" }
        XCTAssertEqual(scoped?.interface, "utun2")
        XCTAssertEqual(scoped?.isTunnel, true)
        let report = VPNRoutingAuditAnalyzer.report(resolvers: resolvers)
        XCTAssertTrue(report.findings.contains { $0.kind == .splitDNS })
        XCTAssertTrue(report.findings.contains { $0.kind == .scopedDNS })
        let splitText = report.findings.first { $0.kind == .splitDNS }?.text ?? ""
        XCTAssertTrue(splitText.contains("corp.example.com"))
        XCTAssertFalse(splitText.contains("local"))
    }

    func testRouteGetParserHandlesNotInTableEvenWithExitZero() {
        XCTAssertNil(
            RouteGetParser.parse("route: writing to routing socket: not in table\n"))
        let parsed = RouteGetParser.parse(
            """
               route to: 1.1.1.1
            destination: default
                   mask: default
                gateway: 100.64.0.1
              interface: utun3
                  flags: <UP,GATEWAY,DONE,STATIC>
            """)
        XCTAssertEqual(parsed?.interface, "utun3")
        XCTAssertEqual(parsed?.gateway, "100.64.0.1")
    }

    func testConnectedServiceWithoutTunnelIsAttributionUnknown() {
        let service = NCService(name: "Corp VPN", status: "Connected", enabled: true, type: "VPN:IKEv2")
        let routes = VPNRouteTableParser.parse("default 192.168.1.1 UGScg en0\n")
        let report = VPNRoutingAuditAnalyzer.report(services: [service], routes: routes)
        XCTAssertTrue(report.connectedServices.count == 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .attributionUnknown })
    }
}
