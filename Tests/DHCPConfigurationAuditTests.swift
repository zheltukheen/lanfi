import XCTest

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

    func testSCUtilParserReadsResolversAndSearchDomains() throws {
        let sample = """
            DNS configuration

            resolver #1
              search domain[0] : lan
              nameserver[0] : 192.168.1.1
              if_index : 13 (en0)
              flags    : Request A records, Reachable

            resolver #2
              domain   : local
              nameserver[0] : 192.168.1.1

            resolver #3
              flags    : Request A records
            """
        let resolvers = SCUtilDNSParser.parse(sample)
        XCTAssertEqual(resolvers.count, 3)
        XCTAssertEqual(resolvers[0].number, 1)
        XCTAssertEqual(resolvers[0].searchDomains, ["lan"])
        XCTAssertEqual(resolvers[0].nameservers, ["192.168.1.1"])
        XCTAssertEqual(resolvers[0].interfaceName, "en0")
        XCTAssertEqual(resolvers[0].flags, ["Request A records", "Reachable"])
        XCTAssertEqual(resolvers[1].domain, "local")
        XCTAssertNil(resolvers[2].domain)
    }

    func testManualDNSParserReadsEmptyAndExplicitLists() {
        XCTAssertEqual(
            ManualDNSParser.parse("There aren't any DNS Servers set on Wi-Fi.\n"), [])
        XCTAssertEqual(ManualDNSParser.parse("1.1.1.1\n8.8.8.8\n"), ["1.1.1.1", "8.8.8.8"])
    }

    func testServiceNameMappingByDevice() {
        let sample = """
            Hardware Port: Wi-Fi
            Device: en0
            Ethernet Address: aa:bb:cc:dd:ee:ff

            Hardware Port: USB 10/100/1000 LAN
            Device: en5
            Ethernet Address: aa:bb:cc:dd:ee:00
            """
        XCTAssertEqual(
            DHCPConfigurationAuditService.serviceName(for: "en0", in: sample), "Wi-Fi")
        XCTAssertEqual(
            DHCPConfigurationAuditService.serviceName(for: "en5", in: sample), "USB 10/100/1000 LAN")
        XCTAssertNil(DHCPConfigurationAuditService.serviceName(for: "en1", in: sample))
    }

    func testCrossCheckFlagsSearchDomainMismatchManualDNSAndDuplicateResolver() {
        let snapshot = DHCPConfigurationSnapshot(
            interface: "en0", assignedIPv4: "192.168.1.10", subnetMask: "255.255.255.0",
            routers: ["192.168.1.1"], dnsServers: ["192.168.1.1"], serverIdentifier: "192.168.1.1",
            leaseSeconds: 86_400, domainName: nil, domainSearch: ["lan"],
            hasClasslessStaticRoutes: false)
        let resolvers = [
            DHCPSystemResolver(
                section: "DNS configuration", number: 1, domain: nil,
                searchDomains: ["corp.example"], nameservers: ["192.168.1.1"],
                interfaceName: "en0", flags: []),
            DHCPSystemResolver(
                section: "DNS configuration (for scoped queries)", number: 1, domain: "local",
                searchDomains: [], nameservers: ["192.168.1.1"], interfaceName: nil, flags: []),
        ]
        let report = DHCPConfigurationAuditAnalyzer.report(
            snapshot: snapshot, interface: "en0", resolvers: resolvers, manualDNS: ["1.1.1.1"])
        let kinds = Set(report.findings.map(\.kind))
        XCTAssertTrue(kinds.contains(.searchDomainMismatch))
        XCTAssertTrue(kinds.contains(.manualDNSOverride))
        XCTAssertTrue(kinds.contains(.duplicateNameserver))
        XCTAssertEqual(report.resolvers.count, 2)
        XCTAssertEqual(report.manualDNS, ["1.1.1.1"])
    }

    func testLinkLocalDNSIsReported() {
        let snapshot = DHCPConfigurationSnapshot(
            interface: "en0", assignedIPv4: "192.168.1.10", subnetMask: "255.255.255.0",
            routers: ["192.168.1.1"], dnsServers: ["169.254.10.1", "fe80::1%en0"],
            serverIdentifier: "192.168.1.1", leaseSeconds: 86_400, domainName: nil,
            domainSearch: [], hasClasslessStaticRoutes: false)
        let report = DHCPConfigurationAuditAnalyzer.report(snapshot: snapshot, interface: "en0")
        let text = report.findings.filter { $0.kind == .linkLocalDNS }.map(\.text).joined()
        XCTAssertTrue(text.contains("169.254.10.1"))
        XCTAssertTrue(text.contains("fe80::1%en0"))
    }
}
