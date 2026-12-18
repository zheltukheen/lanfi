import XCTest

final class TLSInterceptionAuditTests: XCTestCase {
    private func probe(
        host: String, system: Bool, systemOnly: Bool, error: String? = nil
    ) -> TLSInterceptionProbe {
        TLSInterceptionProbe(
            host: host, rootSubject: "Test Root", trustedBySystem: system,
            validWithSystemRootsOnly: systemOnly, error: error)
    }

    func testPublicChainIsNoLocalCAAseen() {
        let report = TLSInterceptionAnalyzer.analyze(probes: [
            probe(host: "a.example", system: true, systemOnly: true),
            probe(host: "b.example", system: true, systemOnly: true),
        ])

        XCTAssertEqual(report.verdict, .notDetected)
        XCTAssertEqual(report.checkedCount, 2)
        XCTAssertEqual(report.interceptedCount, 0)
        XCTAssertTrue(report.summary.contains("2"))
    }

    func testChainTrustedSystemWideButNotBySystemRootsIsIntercepted() {
        let report = TLSInterceptionAnalyzer.analyze(probes: [
            probe(host: "a.example", system: true, systemOnly: false),
            probe(host: "b.example", system: true, systemOnly: true),
        ])

        XCTAssertEqual(report.verdict, .intercepted)
        XCTAssertEqual(report.interceptedCount, 1)
        XCTAssertTrue(report.probes.first?.wasIntercepted == true)
        XCTAssertTrue(report.summary.contains("1 of 2"))
        XCTAssertTrue(report.exportText.contains("Locally trusted CA"))
    }

    func testUntrustedChainAloneIsNotCalledInterception() {
        let report = TLSInterceptionAnalyzer.analyze(probes: [
            probe(host: "a.example", system: false, systemOnly: false)
        ])

        XCTAssertEqual(report.verdict, .notDetected)
        XCTAssertEqual(report.interceptedCount, 0)
        XCTAssertTrue(report.probes.first?.isUntrusted == true)
    }

    func testNoCompletedHandshakeIsUnknown() {
        let report = TLSInterceptionAnalyzer.analyze(probes: [
            probe(host: "a.example", system: false, systemOnly: false, error: "offline")
        ])

        XCTAssertEqual(report.verdict, .unknown)
        XCTAssertEqual(report.checkedCount, 0)
    }

    func testProxyContextIsNamedWhenConfigured() {
        let report = TLSInterceptionAnalyzer.analyze(
            probes: [probe(host: "a.example", system: true, systemOnly: true)],
            proxy: CaptivePortalProxy(http: "proxy.example:8080", https: nil, socks: nil))

        XCTAssertTrue(report.proxyNote?.contains("proxy.example:8080") == true)
        XCTAssertTrue(report.exportText.contains("proxy.example:8080"))
    }

    func testMCPPayloadNamesTheVerdictAndEachProbe() {
        let report = TLSInterceptionAnalyzer.analyze(probes: [
            probe(host: "a.example", system: true, systemOnly: false),
            probe(host: "b.example", system: false, systemOnly: false, error: "offline"),
        ])
        let payload = MCPToolkit.tlsInterceptionPayload(report)

        XCTAssertEqual(payload["verdict"] as? String, "intercepted")
        XCTAssertEqual(payload["proxyConfigured"] as? Bool, false)
        XCTAssertTrue(payload["proxy"] is NSNull)
        let probes = payload["probes"] as? [[String: Any]]
        XCTAssertEqual(probes?.count, 2)
        XCTAssertEqual(probes?.first?["intercepted"] as? Bool, true)
        XCTAssertEqual(probes?.last?["error"] as? String, "offline")
    }
}
