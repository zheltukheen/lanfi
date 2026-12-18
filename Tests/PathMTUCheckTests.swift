import XCTest

final class PathMTUCheckTests: XCTestCase {
    private func env(
        ip: String? = "93.184.216.34", interface: String? = "en0", mtu: Int? = 1500
    ) -> PathMTUEnvironment {
        PathMTUEnvironment(
            targetHost: "example.com", targetIPv4: ip, interfaceName: interface, localMTU: mtu)
    }

    private func probe(
        _ size: Int, _ kind: PathMTUProbeKind, routerMTU: Int? = nil
    ) -> PathMTUProbeResult {
        PathMTUProbeResult(
            packetSize: size, payloadSize: size - 28, kind: kind, routerMTU: routerMTU, detail: nil)
    }

    func testProbePlanIsCappedByLocalMTUAndStandardSize() {
        let plan = PathMTUAnalyzer.probePlan(localMTU: 1400)
        XCTAssertEqual(plan.first, 1400)
        XCTAssertTrue(plan.allSatisfy { $0 <= 1400 })
        XCTAssertEqual(PathMTUAnalyzer.probePlan(localMTU: 9000).first, 1500)
        XCTAssertFalse(plan.contains(1500))
        XCTAssertTrue(PathMTUAnalyzer.probePlan(localMTU: 500).isEmpty)
    }

    func testReplyAtFullSizeIsALowerBound() {
        let report = PathMTUAnalyzer.evaluate(
            environment: env(), probes: [probe(1500, .reply)])
        XCTAssertEqual(report.findings.map(\.kind), [.lowerBound])
        XCTAssertTrue(report.findings[0].text.contains("at least 1500"))
    }

    func testRouterCeilingWithMatchingReplyGivesLowerBound() {
        let report = PathMTUAnalyzer.evaluate(
            environment: env(),
            probes: [
                probe(1500, .fragmentationNeeded, routerMTU: 1400),
                probe(1400, .reply),
            ])
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.routerCeiling))
        XCTAssertTrue(kinds.contains(.lowerBound))
        let lower = report.findings.first { $0.kind == .lowerBound }?.text ?? ""
        XCTAssertTrue(lower.contains("at least 1400"))
        let ceiling = report.findings.first { $0.kind == .routerCeiling }?.text ?? ""
        XCTAssertTrue(ceiling.contains("1400"))
        XCTAssertTrue(ceiling.contains("1500"))
    }

    func testSilentLargePacketIsUnknownNotAnMTU() {
        let report = PathMTUAnalyzer.evaluate(
            environment: env(),
            probes: [
                probe(1500, .noReply),
                probe(1492, .reply),
            ])
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.silentDrop))
        XCTAssertTrue(kinds.contains(.bracketed))
        XCTAssertTrue(report.findings.first { $0.kind == .silentDrop }?.text.contains("cannot tell") == true)
        XCTAssertFalse(kinds.contains(.lowerBound))
    }

    func testNoReplyAtAllIsUnreachableNotZeroMTU() {
        let report = PathMTUAnalyzer.evaluate(
            environment: env(), probes: [probe(1500, .noReply), probe(576, .noReply)])
        XCTAssertEqual(report.findings.map(\.kind), [.unreachable])
        XCTAssertTrue(report.findings[0].text.contains("unknown"))
    }

    func testLocalMessageTooLongIsNotAPathMeasurement() {
        let report = PathMTUAnalyzer.evaluate(
            environment: env(interface: "utun3", mtu: 1400),
            probes: [
                probe(1400, .reply),
                probe(1400, .messageTooLong),
            ])
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.localLimit))
        XCTAssertTrue(kinds.contains(.tunnelCaveat))
        XCTAssertTrue(report.findings.first { $0.kind == .localLimit }?.text.contains("not a path measurement") == true)
    }

    func testUnresolvedTargetIsUnknown() {
        let report = PathMTUAnalyzer.evaluate(environment: env(ip: nil), probes: [])
        XCTAssertEqual(report.findings.map(\.kind), [.unknown])
    }
}
