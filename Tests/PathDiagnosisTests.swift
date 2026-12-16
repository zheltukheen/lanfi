import XCTest

final class PathDiagnosisTests: XCTestCase {
    func testWeakLinkIsBlamedBeforeAnythingElse() {
        let signals = PathSignals(
            rssi: -82, snr: 12, gatewayMs: 40, upstreamMs: 300, lossPercent: 9,
            dnsMs: 400, tlsMs: 900, firstByteMs: 2_000)

        let diagnosis = PathDiagnoser.diagnose(signals)

        XCTAssertEqual(diagnosis.owner, .wifi)
        XCTAssertEqual(diagnosis.firstFailure, .link)
    }

    func testLowSNRAloneFailsTheLink() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -55, snr: 18, gatewayMs: 4, upstreamMs: 30))

        XCTAssertEqual(diagnosis.owner, .wifi)
    }

    func testWeakButUsableSignalPassesTheLink() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -72, snr: 28, gatewayMs: 5, upstreamMs: 25))

        XCTAssertEqual(diagnosis.owner, .healthy)
    }

    func testHealthyNumbersBlameNobody() {
        let signals = PathSignals(
            rssi: -48, snr: 42, gatewayMs: 3, upstreamMs: 22, lossPercent: 0,
            dnsMs: 12, tlsMs: 40, firstByteMs: 120)

        let diagnosis = PathDiagnoser.diagnose(signals)

        XCTAssertEqual(diagnosis.owner, .healthy)
        XCTAssertNil(diagnosis.firstFailure)
    }

    func testSlowGatewayBlamesTheLocalNetwork() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -55, snr: 35, gatewayMs: 60, upstreamMs: 80))

        XCTAssertEqual(diagnosis.owner, .localNetwork)
        XCTAssertEqual(diagnosis.firstFailure, .gateway)
    }

    func testLossAtThePublicHostBlamesTheProvider() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -50, snr: 40, gatewayMs: 4, upstreamMs: 60, lossPercent: 7))

        XCTAssertEqual(diagnosis.owner, .isp)
        XCTAssertEqual(diagnosis.firstFailure, .upstream)
    }

    func testSlowUpstreamHopBlamesTheProvider() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -50, snr: 40, gatewayMs: 4, upstreamMs: 320))

        XCTAssertEqual(diagnosis.owner, .isp)
    }

    func testSlowNameLookupBlamesTheResolverWhenEverythingBeforeItIsFine() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(
                rssi: -45, snr: 40, gatewayMs: 3, upstreamMs: 25, lossPercent: 0,
                dnsMs: 250))

        XCTAssertEqual(diagnosis.owner, .dns)
        XCTAssertEqual(diagnosis.firstFailure, .dns)
    }

    func testSlowHandshakeBlamesThePath() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(
                rssi: -45, snr: 40, gatewayMs: 3, upstreamMs: 25, lossPercent: 0,
                dnsMs: 15, tlsMs: 480))

        XCTAssertEqual(diagnosis.owner, .path)
    }

    func testSlowFirstByteBlamesTheServerWhenThePathIsFine() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(
                rssi: -45, snr: 40, gatewayMs: 3, upstreamMs: 25, lossPercent: 0,
                dnsMs: 15, tlsMs: 60, firstByteMs: 1_500))

        XCTAssertEqual(diagnosis.owner, .server)
        XCTAssertEqual(diagnosis.firstFailure, .server)
    }

    func testNoMeasurementsIsUnknownNotHealthy() {
        let diagnosis = PathDiagnoser.diagnose(PathSignals())

        XCTAssertEqual(diagnosis.owner, .unknown)
        XCTAssertTrue(diagnosis.checks.allSatisfy { $0.passed == nil })
    }

    func testChecksStayInPathOrder() {
        let diagnosis = PathDiagnoser.diagnose(
            PathSignals(rssi: -50, snr: 40, gatewayMs: 4, upstreamMs: 20))

        XCTAssertEqual(diagnosis.checks.map(\.layer), PathLayer.allCases)
    }

    func testMissingLaterLayerKeepsEarlierPasses() {
        let diagnosis = PathDiagnoser.diagnose(PathSignals(rssi: -50, snr: 40))

        XCTAssertEqual(diagnosis.owner, .healthy)
        XCTAssertEqual(diagnosis.checks.first { $0.layer == .dns }?.passed, nil)
    }

    func testDiagnosticsPayloadCarriesTheLayeredVerdict() throws {
        let report = DemoData.diagnosticsReport()
        let payload = MCPToolkit.diagnosticsPayload(report)

        let verdict = try XCTUnwrap(payload["pathDiagnosis"] as? [String: Any])
        XCTAssertNotNil(verdict["owner"] as? String)
        XCTAssertEqual((verdict["layers"] as? [[String: Any]])?.count, PathLayer.allCases.count)
        XCTAssertTrue(verdict["firstFailure"] is NSNull || verdict["firstFailure"] is String)
        let signals = try XCTUnwrap(verdict["signals"] as? [String: Any])
        XCTAssertNotNil(signals["rssi"] as? Int)
        XCTAssertNotNil(signals["gatewayMs"] as? Double)

        var sparse = PathDiagnoser.diagnose(PathSignals(rssi: -45))
        sparse.signals = PathSignals(rssi: -45)
        let sparseVerdict =
            MCPToolkit.diagnosticsPayload(
                DiagnosticsReport(
                    id: "sparse", startedAt: Date(), finishedAt: Date(),
                    snapshot: report.snapshot, checks: [], pathDiagnosis: sparse))["pathDiagnosis"]
            as? [String: Any]
        let sparseSignals = try XCTUnwrap(sparseVerdict?["signals"] as? [String: Any])
        XCTAssertTrue(sparseSignals["gatewayMs"] is NSNull)

        let unmeasured = PathDiagnoser.diagnose(PathSignals())
        let layers = try XCTUnwrap(
            MCPToolkit.diagnosticsPayload(
                DiagnosticsReport(
                    id: "x", startedAt: Date(), finishedAt: Date(),
                    snapshot: report.snapshot, checks: [], pathDiagnosis: unmeasured)
            )["pathDiagnosis"] as? [String: Any])
        let first = try XCTUnwrap((layers["layers"] as? [[String: Any]])?.first)
        XCTAssertTrue(first["passed"] is NSNull)
        XCTAssertTrue(layers["firstFailure"] is NSNull)
    }
}
