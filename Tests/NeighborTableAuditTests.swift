import XCTest
@testable import LanFi

final class NeighborTableAuditTests: XCTestCase {
    func testParsesARPEntriesAndIncomplete() {
        let text = """
            ? (192.168.1.1) at aa:bb:cc:dd:ee:ff on en0 ifscope [ethernet]
            ? (192.168.1.2) at (incomplete) on en0 ifscope [ethernet]
            ? (192.168.1.3) at 02:11:22:33:44:55 on en1 ifscope permanent [ethernet]
            """
        let entries = ARPTableParser.parse(text)
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[0].ip, "192.168.1.1")
        XCTAssertEqual(entries[0].mac, "aa:bb:cc:dd:ee:ff")
        XCTAssertEqual(entries[0].interface, "en0")
        XCTAssertFalse(entries[0].isIncomplete)
        XCTAssertTrue(entries[1].isIncomplete)
        XCTAssertNil(entries[1].mac)
        XCTAssertTrue(entries[2].isPermanent)
        XCTAssertTrue(entries[2].isLocallyAdministered)
    }

    func testParsesNDPWithInterfaceSuffixAndState() {
        let text = """
            fe80::1%en0 if=en0 flags=21 lladdr aa:bb:cc:dd:ee:01 router REACHABLE
            fe80::2%en0 if=en0 flags=21 lladdr (incomplete) STALE
            """
        let entries = NDPTableParser.parse(text)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].ip, "fe80::1")
        XCTAssertEqual(entries[0].interface, "en0")
        XCTAssertEqual(entries[0].mac, "aa:bb:cc:dd:ee:01")
        XCTAssertEqual(entries[0].state, "REACHABLE")
        XCTAssertTrue(entries[1].isIncomplete)
        XCTAssertEqual(entries[1].state, "STALE")
    }

    func testAnalyzerFlagsDuplicateIPAndIncomplete() {
        let ipv4 = ARPTableParser.parse(
            """
            ? (192.168.1.1) at aa:bb:cc:dd:ee:01 on en0 ifscope [ethernet]
            ? (192.168.1.1) at aa:bb:cc:dd:ee:02 on en0 ifscope [ethernet]
            ? (192.168.1.9) at (incomplete) on en0 ifscope [ethernet]
            """)
        let report = NeighborTableAuditAnalyzer.report(ipv4: ipv4, ipv6: [])
        XCTAssertEqual(report.incompleteCount, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .duplicateIP })
        XCTAssertTrue(report.findings.contains { $0.kind == .incomplete })
        XCTAssertTrue(report.findings.contains { $0.kind == .summary })
    }

    func testAnalyzerReportsEmptyTables() {
        let report = NeighborTableAuditAnalyzer.report(ipv4: [], ipv6: [])
        XCTAssertEqual(report.findings.map(\.kind), [.empty])
    }

    func testMalformedMACIsCountedWithoutCrashing() {
        let entries = ARPTableParser.parse("? (192.168.1.5) at zz:zz:zz:zz:zz:zz on en0 ifscope [ethernet]")
        XCTAssertEqual(entries.count, 1)
        XCTAssertNil(entries[0].mac)
        XCTAssertTrue(entries[0].isMalformed)
        let report = NeighborTableAuditAnalyzer.report(ipv4: entries, ipv6: [])
        XCTAssertTrue(report.findings.contains { $0.kind == .malformed })
    }
}
