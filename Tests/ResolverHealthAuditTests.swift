import XCTest

final class ResolverHealthAuditTests: XCTestCase {
    func testScutilParserReadsSectionsDomainsAndFlags() {
        let text = """
            DNS configuration

            resolver #1
              search domain[0] : lan
              nameserver[0] : 192.168.1.1
              if_index : 14 (en0)
              flags    : Request A records
              reach    : 0x00020002 (Reachable,Directly Reachable Address)
              order    : 200000

            resolver #2
              domain   : local
              options  : mdns
              timeout  : 5
              reach    : 0x00000000 (Not Reachable)
              order    : 300000

            resolver #3
              domain   : corp.example
              nameserver[0] : 10.0.0.53
              flags    : Supplemental, Request A records
              reach    : 0x00000002 (Reachable)
              order    : 103000

            DNS configuration (for scoped queries)

            resolver #1
              nameserver[0] : 198.18.0.1
              if_index : 27 (utun4)
              flags    : Scoped, Request A records
              reach    : 0x00000003 (Reachable,Transient Connection)
            """
        let blocks = ScutilDNSParser.parse(text)
        XCTAssertEqual(blocks.count, 4)
        XCTAssertEqual(blocks[0].id, "main-1")
        XCTAssertEqual(blocks[0].interfaceName, "en0")
        XCTAssertEqual(blocks[0].order, 200000)
        XCTAssertEqual(blocks[0].searchDomains, ["lan"])
        XCTAssertEqual(blocks[1].domain, "local")
        XCTAssertTrue(blocks[1].isMDNS)
        XCTAssertEqual(blocks[1].reachValue, 0)
        XCTAssertTrue(blocks[2].isSupplemental)
        XCTAssertEqual(blocks[3].id, "scoped-1")
        XCTAssertTrue(blocks[3].isScoped)
        XCTAssertEqual(blocks[3].interfaceName, "utun4")
    }

    func testResolverHealthAnalyzerReportsDuplicatesTiesAndUnreachable() {
        let defaultBlock = ScutilDNSResolverBlock(
            id: "main-1", isScoped: false, domain: nil, nameservers: ["192.168.1.1"],
            searchDomains: ["lan"], order: 200000, reachValue: 2, reachText: "Reachable",
            interfaceName: "en0", isMDNS: false, isSupplemental: false)
        let vpnBlock = ScutilDNSResolverBlock(
            id: "scoped-1", isScoped: true, domain: nil, nameservers: ["192.168.1.1"],
            searchDomains: [], order: 0, reachValue: 0, reachText: "Not Reachable",
            interfaceName: "utun4", isMDNS: false, isSupplemental: false)
        let tieA = ScutilDNSResolverBlock(
            id: "main-2", isScoped: false, domain: "corp.example", nameservers: ["10.0.0.53"],
            searchDomains: [], order: 103000, reachValue: 2, reachText: "Reachable",
            interfaceName: nil, isMDNS: false, isSupplemental: true)
        let tieB = ScutilDNSResolverBlock(
            id: "main-3", isScoped: false, domain: "corp.example", nameservers: ["10.0.0.54"],
            searchDomains: [], order: 103000, reachValue: 2, reachText: "Reachable",
            interfaceName: nil, isMDNS: false, isSupplemental: true)
        let report = ResolverHealthAnalyzer.report(
            blocks: [defaultBlock, vpnBlock, tieA, tieB], defaultInterface: "en9")
        XCTAssertTrue(report.readable)
        XCTAssertTrue(report.findings.contains { $0.kind == .duplicateServer })
        XCTAssertTrue(report.findings.contains { $0.kind == .orderTie })
        XCTAssertTrue(report.findings.contains { $0.kind == .notReachable })
        XCTAssertTrue(report.findings.contains { $0.kind == .interfaceWithoutResolver })
        XCTAssertFalse(report.findings.contains { $0.kind == .noDefaultResolver })
        XCTAssertEqual(report.uniqueNameservers.sorted(), ["10.0.0.53", "10.0.0.54", "192.168.1.1"])
    }

    func testResolverHealthAnalyzerHandlesMDNSNotReachableAndMissingDefault() {
        let mdns = ScutilDNSResolverBlock(
            id: "main-2", isScoped: false, domain: "local", nameservers: [],
            searchDomains: [], order: 300000, reachValue: 0, reachText: "Not Reachable",
            interfaceName: nil, isMDNS: true, isSupplemental: false)
        let domainOnly = ScutilDNSResolverBlock(
            id: "main-1", isScoped: false, domain: "corp.example", nameservers: ["10.0.0.53"],
            searchDomains: [], order: 103000, reachValue: 2, reachText: "Reachable",
            interfaceName: nil, isMDNS: false, isSupplemental: false)
        let report = ResolverHealthAnalyzer.report(
            blocks: [mdns, domainOnly], defaultInterface: nil)
        XCTAssertFalse(report.findings.contains { $0.kind == .notReachable })
        XCTAssertTrue(report.findings.contains { $0.kind == .noDefaultResolver })

        let unreadable = ResolverHealthAnalyzer.report(blocks: nil, defaultInterface: "en0")
        XCTAssertFalse(unreadable.readable)
        XCTAssertTrue(unreadable.findings.contains { $0.kind == .unreadable })
    }
}
