import XCTest

final class TCPIPStackAuditTests: XCTestCase {
    private let ipSample = """
        ip:
        \t1000 total packets received
        \t\t3 bad header checksums
        \t\t4 with size smaller than minimum
        \t900 packet(s) sent from this host
        \t\t2 output packet(s) dropped due to no bufs, etc.
        \t\t1 output packet(s) discarded due to no route
        """

    private let udpSample = """
        udp:
        \t500 datagram(s) received
        \t\t2 with bad checksum
        \t\t5 dropped due to no socket
        \t\t1 dropped due to full socket buffers
        \t400 datagram(s) output
        """

    private let ip6Sample = """
        ip6:
        \t900 total packets received
        \t\t1 bad header checksum
        \t800 packet(s) sent from this host
        """

    private let icmp6Sample = """
        icmp6:
        \t4 message(s) with bad checksum
        \t7 error(s) not generated because rate limitation
        """

    private let interfaceSample = """
        Name       Mtu   Network       Address            Ipkts Ierrs     Ibytes    Opkts Oerrs     Obytes  Coll Drop
        en0        1500  <Link#4>    a4:83:e7:00:00:01     1000     2     123456      900     1      654321     0    1
        en0        1500  192.168.1.0   192.168.1.20        1000     -     123456      900     -      654321     -    -
        """

    private let mbufSample = """
        800/1200 mbufs in use:
        \t120 mbufs allocated to data
        \t500/600 mbuf 2KB clusters in use
        1200 KB allocated to network (4% in use)
        3 requests for memory denied
        """

    private func snapshot(
        at time: TimeInterval, ip: [String: UInt64], ip6: [String: UInt64] = [:],
        udp: [String: UInt64] = [:], icmp6: [String: UInt64] = [:],
        interface: TCPIPInterfaceCounters? = nil, mbuf: TCPIPMbufCounters? = nil
    ) -> TCPIPStackSnapshot {
        TCPIPStackSnapshot(
            capturedAt: Date(timeIntervalSince1970: time), ip: ip, ip6: ip6, udp: udp,
            icmp6: icmp6, interface: interface, mbuf: mbuf)
    }

    func testProtocolParserValidatesSectionAndSkipsUnknownLines() throws {
        let parsed = try XCTUnwrap(NetstatProtocolParser.parse(ipSample, expectedSection: "ip"))
        XCTAssertEqual(parsed["total packets received"], 1000)
        XCTAssertEqual(parsed["bad header checksums"], 3)
        XCTAssertEqual(parsed["output packet(s) dropped due to no bufs, etc."], 2)
        XCTAssertNil(NetstatProtocolParser.parse(ipSample, expectedSection: "udp"))
        XCTAssertNil(NetstatProtocolParser.parse("netstat: warning", expectedSection: "ip"))
    }

    func testInterfaceParserUsesOnlyTheLinkRow() throws {
        let counters = try XCTUnwrap(NetstatInterfaceParser.parse(interfaceSample))
        XCTAssertEqual(counters.name, "en0")
        XCTAssertEqual(counters.ipackets, 1000)
        XCTAssertEqual(counters.ierrors, 2)
        XCTAssertEqual(counters.drops, 1)
        XCTAssertEqual(counters.collisions, 0)
    }

    func testInterfaceParserHandlesEmptyAddressColumn() throws {
        let sample = """
            Name       Mtu   Network       Address            Ipkts Ierrs     Ibytes    Opkts Oerrs     Obytes  Coll Drop
            utun4      1500  <Link#23>                      2340024     0 2779511681  1137393     0  483778491     0   0
            utun4      1500  198.18.0/16   198.18.0.2       2340024     - 2779511681  1137393     -  483778491     -   -
            """
        let counters = try XCTUnwrap(NetstatInterfaceParser.parse(sample))
        XCTAssertEqual(counters.name, "utun4")
        XCTAssertEqual(counters.ipackets, 2340024)
        XCTAssertEqual(counters.ierrors, 0)
        XCTAssertEqual(counters.ibytes, 2779511681)
        XCTAssertEqual(counters.opackets, 1137393)
        XCTAssertEqual(counters.oerrors, 0)
        XCTAssertEqual(counters.obytes, 483778491)
        XCTAssertEqual(counters.collisions, 0)
        XCTAssertEqual(counters.drops, 0)
    }

    func testMbufParserReadsCurrentAndCumulativeValues() throws {
        let mbuf = try XCTUnwrap(NetstatMbufParser.parse(mbufSample))
        XCTAssertEqual(mbuf.mbufsInUse, 800)
        XCTAssertEqual(mbuf.mbufsTotal, 1200)
        XCTAssertEqual(mbuf.memoryDenied, 3)
        XCTAssertEqual(mbuf.memoryDelayed, 0)
    }

    func testDeltaReportIsHonestAboutTCPAndHostWideScope() throws {
        let old = snapshot(
            at: 0, ip: try XCTUnwrap(NetstatProtocolParser.parse(ipSample, expectedSection: "ip")),
            ip6: try XCTUnwrap(NetstatProtocolParser.parse(ip6Sample, expectedSection: "ip6")),
            udp: try XCTUnwrap(NetstatProtocolParser.parse(udpSample, expectedSection: "udp")),
            icmp6: try XCTUnwrap(
                NetstatProtocolParser.parse(icmp6Sample, expectedSection: "icmp6")),
            interface: try XCTUnwrap(NetstatInterfaceParser.parse(interfaceSample)),
            mbuf: try XCTUnwrap(NetstatMbufParser.parse(mbufSample)))
        var ip = try XCTUnwrap(NetstatProtocolParser.parse(ipSample, expectedSection: "ip"))
        ip["total packets received"] = 1100
        ip["bad header checksums"] = 5
        var udp = try XCTUnwrap(NetstatProtocolParser.parse(udpSample, expectedSection: "udp"))
        udp["dropped due to no socket"] = 9
        var mbuf = try XCTUnwrap(NetstatMbufParser.parse(mbufSample))
        mbuf = TCPIPMbufCounters(
            mbufsInUse: 850, mbufsTotal: 1200, memoryDenied: 4,
            memoryDelayed: mbuf.memoryDelayed)
        let new = snapshot(
            at: 5, ip: ip, ip6: old.ip6, udp: udp, icmp6: old.icmp6, interface: old.interface,
            mbuf: mbuf)
        let report = TCPIPStackAuditAnalyzer.report(baseline: old, current: new)
        XCTAssertEqual(report.duration, 5, accuracy: 0.001)
        XCTAssertEqual(report.delta.ipReceived, 100)
        XCTAssertEqual(report.delta.ipBadHeaderChecksums, 2)
        XCTAssertEqual(report.delta.udpNoSocket, 4)
        XCTAssertEqual(report.delta.mbufDenied, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .tcpUnavailable })
        XCTAssertTrue(report.findings.contains { $0.kind == .udpIssue })
        XCTAssertTrue(report.findings.contains { $0.kind == .mbufDenied })
        XCTAssertTrue(report.findings.contains { $0.kind == .checksum })
        let tcp = try XCTUnwrap(report.findings.first { $0.kind == .tcpUnavailable })
        XCTAssertTrue(tcp.text.contains("without root"))
        XCTAssertTrue(report.caveat.contains("host-wide"))
    }

    func testDecreaseIsTreatedAsResetAndNotNegative() throws {
        let old = snapshot(at: 0, ip: ["total packets received": 500], udp: ["datagram(s) received": 20])
        let new = snapshot(at: 3, ip: ["total packets received": 100], udp: ["datagram(s) received": 25])
        let report = TCPIPStackAuditAnalyzer.report(baseline: old, current: new)
        XCTAssertEqual(report.delta.ipReceived, 0)
        XCTAssertEqual(report.delta.counterResets, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .counterReset })
    }

    func testUnavailableCountersAreNotQuiet() {
        let empty = snapshot(at: 0, ip: [:], udp: [:])
        let report = TCPIPStackAuditAnalyzer.report(baseline: empty, current: snapshot(at: 2, ip: [:], udp: [:]))
        XCTAssertTrue(report.findings.contains { $0.kind == .unavailable })
        XCTAssertFalse(report.findings.contains { $0.kind == .quiet })
        XCTAssertFalse(report.ipMeasured)
    }

    func testFlatWindowIsQuietButNotACleanVerdict() {
        let ip: [String: UInt64] = ["total packets received": 10]
        let report = TCPIPStackAuditAnalyzer.report(
            baseline: snapshot(at: 0, ip: ip), current: snapshot(at: 2, ip: ip))
        XCTAssertTrue(report.findings.contains { $0.kind == .quiet })
        XCTAssertTrue(report.findings.contains { $0.kind == .tcpUnavailable })
        XCTAssertTrue(report.caveat.contains("ill-defined"))
    }
}
