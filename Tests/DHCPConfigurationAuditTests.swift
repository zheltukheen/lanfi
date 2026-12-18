import XCTest
@testable import LanFi

final class DHCPConfigurationAuditTests: XCTestCase {
    private func packet(
        yiaddr: String = "192.168.4.10",
        mask: String = "255.255.255.0",
        router: String = "{192.168.4.1}",
        dns: String = "{192.168.4.1}",
        server: String = "192.168.4.1",
        lease: String = "0x164a",
        extra: String = ""
    ) -> String {
        """
        op = 2
        yiaddr = \(yiaddr)
        options:
        Options count is 6
        subnet_mask (ip): \(mask)
        router (ip_mult): \(router)
        domain_name_server (ip_mult): \(dns)
        lease_time (uint32): \(lease)
        server_identifier (ip): \(server)
        \(extra)
        end (none):
        """
    }

    func testCleanAppleExampleHasNoWarnings() {
        let snapshot = DHCPPacketParser.parse(packet(), interface: "en0")
        XCTAssertEqual(snapshot?.assignedIPv4, "192.168.4.10")
        XCTAssertEqual(snapshot?.routers, ["192.168.4.1"])
        XCTAssertEqual(snapshot?.leaseSeconds, 5706)
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        XCTAssertEqual(report.findings.map(\.kind), [.summary])
    }

    func testDuplicateRouterAndDNSAreFlagged() {
        let snapshot = DHCPPacketParser.parse(
            packet(router: "{192.168.4.1, 192.168.4.1}", dns: "{192.168.4.1, 192.168.4.1}"),
            interface: "en0")
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        XCTAssertTrue(report.findings.contains { $0.kind == .duplicateRouter })
        XCTAssertTrue(report.findings.contains { $0.kind == .duplicateDNS })
    }

    func testGatewayOutsideSubnetIsFlagged() {
        let snapshot = DHCPPacketParser.parse(
            packet(yiaddr: "192.168.20.34", mask: "255.255.254.0", router: "{10.0.0.1}"),
            interface: "en0")
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        XCTAssertTrue(report.findings.contains { $0.kind == .gatewayOutsideSubnet })
    }

    func testOffLinkDNSIsInformational() {
        let snapshot = DHCPPacketParser.parse(
            packet(dns: "{8.8.8.8, 8.8.4.4}"), interface: "en0")
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        let finding = report.findings.first { $0.kind == .dnsOutsideSubnet }
        XCTAssertNotNil(finding)
        XCTAssertTrue(finding?.text.contains("public resolver") == true)
    }

    func testLeaseAnomaliesAndMissingLeaseTime() {
        let infinite = DHCPPacketParser.parse(packet(lease: "0xffffffff"), interface: "en0")
        let infiniteReport = DHCPConfigurationAuditAnalyzer.report(snapshot: infinite, interface: "en0")
        XCTAssertTrue(infiniteReport.findings.contains { $0.kind == .infiniteLease })

        let short = DHCPPacketParser.parse(packet(lease: "0x3c"), interface: "en0")
        let shortReport = DHCPConfigurationAuditAnalyzer.report(snapshot: short, interface: "en0")
        XCTAssertTrue(shortReport.findings.contains { $0.kind == .shortLease })

        let missing = packet().replacingOccurrences(of: "lease_time (uint32): 0x164a\n", with: "")
        let missingSnapshot = DHCPPacketParser.parse(missing, interface: "en0")
        let missingReport = DHCPConfigurationAuditAnalyzer.report(
            snapshot: missingSnapshot, interface: "en0")
        XCTAssertTrue(missingReport.findings.contains { $0.kind == .missingLeaseTime })
    }

    func testClasslessStaticRoutesShadowRouter() {
        let snapshot = DHCPPacketParser.parse(
            packet(extra: "classless_static_route (string): 0,10,0,1,1"), interface: "en0")
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        XCTAssertTrue(report.findings.contains { $0.kind == .routerShadowed })
    }

    func testOption119WireParserHandlesCompressionAndRejectsLoops() {
        let rfcAggregate: [UInt8] = [
            0x03, 0x65, 0x6e, 0x67, 0x05, 0x61, 0x70, 0x70, 0x6c, 0x65, 0x03, 0x63, 0x6f, 0x6d, 0x00,
            0x09, 0x6d, 0x61, 0x72, 0x6b, 0x65, 0x74, 0x69, 0x6e, 0x67, 0xc0, 0x04,
        ]
        XCTAssertEqual(
            DHCPDomainSearchParser.parse(rfcAggregate) ?? [], ["eng.apple.com", "marketing.apple.com"])
        let simple: [UInt8] = [0x03, 0x6c, 0x61, 0x6e, 0x00, 0x03, 0x66, 0x6f, 0x6f, 0xc0, 0x00]
        XCTAssertEqual(DHCPDomainSearchParser.parse(simple) ?? [], ["lan", "foo.lan"])
        let selfLoop: [UInt8] = [0x03, 0x6c, 0x61, 0x6e, 0xc0, 0x00]
        XCTAssertNil(DHCPDomainSearchParser.parse(selfLoop))
        let plainASCII = Array("device-services.comcast.net".utf8) + [0]
        XCTAssertNil(DHCPDomainSearchParser.parse(plainASCII))
    }

    func testDomainSearchTextLineIsParsed() {
        let text = packet(extra: "domain_search (dns_namelist): {lan, home, homelab}")
        let snapshot = DHCPPacketParser.parse(text, interface: "en0")
        XCTAssertEqual(snapshot?.domainSearch, ["lan", "home", "homelab"])
    }

    func testEmptyOutputIsNoLease() {
        let snapshot = DHCPPacketParser.parse("", interface: "en0")
        XCTAssertNil(snapshot)
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        XCTAssertEqual(report.findings.map(\.kind), [.noLease])
    }
}
