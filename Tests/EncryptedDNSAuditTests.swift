import XCTest

final class EncryptedDNSAuditTests: XCTestCase {
    func testDHCPOption162ParserReadsDNRFlagAndServer() {
        let withDNR = """
            domain_name_server (ip_mult): {172.29.63.254}
            encrypted_dns_server (dns_dnr_data): { 0x0001 }
            """
        let parsed = DHCPEncryptedDNSParser.parse(withDNR)
        XCTAssertEqual(parsed.advertised, true)
        XCTAssertEqual(parsed.dnsServer, "172.29.63.254")

        let plain = "domain_name_server (ip_mult): {192.168.1.1, 192.168.1.2}"
        let plainParsed = DHCPEncryptedDNSParser.parse(plain)
        XCTAssertEqual(plainParsed.advertised, false)
        XCTAssertEqual(plainParsed.dnsServer, "192.168.1.1")

        let unreadable = DHCPEncryptedDNSParser.parse("** Error: The parameters were not valid.")
        XCTAssertNil(unreadable.advertised)
        XCTAssertNil(unreadable.dnsServer)
    }

    func testDDRResponseParserSeparatesStates() {
        let advertised = """
            ;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1234
            ;; flags: qr rd ra; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 0
            _dns.resolver.arpa. 300 IN TYPE64 \\# 12 0002 00
            """
        XCTAssertEqual(DDRResponseParser.parse(advertised), .advertised)

        let empty = """
            ;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1
            ;; flags: qr rd ra; QUERY: 1, ANSWER: 0, AUTHORITY: 0, ADDITIONAL: 0
            """
        XCTAssertEqual(DDRResponseParser.parse(empty), .notAdvertised)

        let nxdomain = ";; ->>HEADER<<- opcode: QUERY, status: NXDOMAIN, id: 1"
        XCTAssertEqual(DDRResponseParser.parse(nxdomain), .notAdvertised)

        let refused = ";; ->>HEADER<<- opcode: QUERY, status: REFUSED, id: 1"
        XCTAssertEqual(DDRResponseParser.parse(refused), .refused)

        let timeout = ";; connection timed out; no servers could be reached"
        XCTAssertEqual(DDRResponseParser.parse(timeout), .notMeasurable)
        XCTAssertEqual(DDRResponseParser.parse(""), .notMeasurable)
    }

    func testLocalResolverProbeReadsInterfaceAndLoopback() {
        let nwi = """
            IPv4 network interface information
             utun4 : flags : 0x5 (IPv4,DNS)
                address : 198.18.0.2
            Network interfaces: utun4 en5 en0
            """
        XCTAssertEqual(LocalResolverProbe.physicalInterface(nwi), "en5")

        let dns = """
            resolver #1
              nameserver[0] : 198.18.0.1
              if_index : 27 (utun4)
            resolver #2
              nameserver[0] : 127.0.0.1
            """
        XCTAssertEqual(LocalResolverProbe.loopbackNameserver(dns), "127.0.0.1")
        XCTAssertNil(LocalResolverProbe.loopbackNameserver("resolver #1\n  nameserver[0] : 192.168.1.1"))
    }

    func testEncryptedDNSAnalyzerReportsCalmFindings() {
        let advertised = EncryptedDNSAnalyzer.report(
            interface: "en0",
            packet: "domain_name_server (ip_mult): {172.29.63.254}\nencrypted_dns_server (dns_dnr_data): {0x00}",
            dnsServer: nil, ddr: .advertised, loopbackNameserver: "127.0.0.1")
        XCTAssertEqual(advertised.dnrAdvertised, true)
        XCTAssertEqual(advertised.dnsServer, "172.29.63.254")
        XCTAssertTrue(advertised.findings.contains { $0.kind == .dnrAdvertised })
        XCTAssertTrue(advertised.findings.contains { $0.kind == .ddrAdvertised })
        XCTAssertTrue(advertised.findings.contains { $0.kind == .loopbackProxy })
        let ddrText = advertised.findings.first { $0.kind == .ddrAdvertised }?.text ?? ""
        XCTAssertTrue(ddrText.contains("TLS validation"))

        let quiet = EncryptedDNSAnalyzer.report(
            interface: "en0", packet: "domain_name_server (ip_mult): {192.168.1.1}",
            dnsServer: "192.168.1.1", ddr: .notAdvertised, loopbackNameserver: nil)
        XCTAssertEqual(quiet.dnrAdvertised, false)
        XCTAssertTrue(quiet.findings.contains { $0.kind == .dnrNotAdvertised })
        XCTAssertTrue(quiet.findings.contains { $0.kind == .ddrNotAdvertised })
        XCTAssertFalse(quiet.findings.contains { $0.kind == .loopbackProxy })

        let unreadable = EncryptedDNSAnalyzer.report(
            interface: nil, packet: "", dnsServer: nil, ddr: .notQueried, loopbackNameserver: nil)
        XCTAssertNil(unreadable.dnrAdvertised)
        XCTAssertTrue(unreadable.findings.contains { $0.kind == .unreadable })
        XCTAssertTrue(unreadable.findings.contains { $0.kind == .noDNSServer })

        let timeout = EncryptedDNSAnalyzer.report(
            interface: "en0", packet: "domain_name_server (ip_mult): {192.168.1.1}",
            dnsServer: "192.168.1.1", ddr: .notMeasurable, loopbackNameserver: nil)
        XCTAssertTrue(timeout.findings.contains { $0.kind == .ddrNotMeasurable })
    }
}
