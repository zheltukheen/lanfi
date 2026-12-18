import XCTest

final class ProxyAuditTests: XCTestCase {
    func testParserReadsEnabledProxiesPACAndExceptions() {
        let raw: [String: Any] = [
            "HTTPEnable": NSNumber(value: 1), "HTTPProxy": "proxy.local", "HTTPPort": NSNumber(value: 8080),
            "HTTPSEnable": NSNumber(value: 0), "HTTPSProxy": "ignored.local", "HTTPSPort": NSNumber(value: 8443),
            "SOCKSEnable": NSNumber(value: 1), "SOCKSProxy": "socks.local", "SOCKSPort": NSNumber(value: 1080),
            "ProxyAutoConfigEnable": NSNumber(value: 1),
            "ProxyAutoConfigURLString": "http://wpad.local/proxy.pac",
            "ProxyAutoDiscoveryEnable": NSNumber(value: 0),
            "ExceptionsList": ["*.local", "169.254/16"],
            "ExcludeSimpleHostnames": NSNumber(value: 1),
            "FallBackAllowed": NSNumber(value: 0),
        ]
        let settings = ProxySettingsParser.parse(raw)
        XCTAssertEqual(settings.http?.text, "proxy.local:8080")
        XCTAssertNil(settings.https)
        XCTAssertEqual(settings.socks?.text, "socks.local:1080")
        XCTAssertTrue(settings.pacEnabled)
        XCTAssertEqual(settings.pacURL, "http://wpad.local/proxy.pac")
        XCTAssertFalse(settings.autoDiscovery)
        XCTAssertEqual(settings.exceptions, ["*.local", "169.254/16"])
        XCTAssertTrue(settings.excludeSimpleHostnames)
        XCTAssertFalse(settings.fallbackAllowed)
    }

    func testNoProxyFindingKeepsAppOverrideCaveat() {
        let report = ProxyAuditAnalyzer.report(settings: .empty)
        XCTAssertEqual(report.findings.map(\.kind), [.noProxy])
        XCTAssertTrue(report.findings[0].text.contains("own proxy settings"))
    }

    func testPACProbeWithTokenDoesNotClaimSelectedProxy() {
        let settings = ProxySettingsParser.parse([
            "ProxyAutoConfigEnable": NSNumber(value: 1),
            "ProxyAutoConfigURLString": "http://wpad.local/proxy.pac",
        ])
        let probe = ProxyPACProbeOutcome(
            url: "http://wpad.local/proxy.pac", statusCode: 200,
            contentType: "application/x-ns-proxy-autoconfig", byteCount: 120, truncated: false,
            containsFindProxyForURL: true, error: nil)
        let report = ProxyAuditAnalyzer.report(settings: settings, pacProbe: probe)
        XCTAssertTrue(report.findings.map(\.kind).contains(.pac))
        let text = report.findings.first { $0.kind == .pacProbe }?.text ?? ""
        XCTAssertTrue(text.contains("not executed"))
        XCTAssertTrue(text.contains("not known"))
        XCTAssertFalse(text.lowercased().contains("valid"))
    }

    func testPACFetchErrorDoesNotJudgeContent() {
        let settings = ProxySettingsParser.parse([
            "ProxyAutoConfigEnable": NSNumber(value: 1),
            "ProxyAutoConfigURLString": "http://wpad.local/proxy.pac",
        ])
        let probe = ProxyPACProbeOutcome(
            url: "http://wpad.local/proxy.pac", statusCode: nil, contentType: nil, byteCount: nil,
            truncated: false, containsFindProxyForURL: nil, error: "timed out")
        let report = ProxyAuditAnalyzer.report(settings: settings, pacProbe: probe)
        let text = report.findings.first { $0.kind == .pacProbe }?.text ?? ""
        XCTAssertTrue(text.contains("timed out"))
        XCTAssertTrue(text.contains("No conclusion"))
    }

    func testInlinePACAndWPADAreReportedAsUnchecked() {
        let settings = ProxySettingsParser.parse([
            "ProxyAutoConfigEnable": NSNumber(value: 1),
            "ProxyAutoConfigJavaScript": "function FindProxyForURL(){return 'DIRECT';}",
            "ProxyAutoDiscoveryEnable": NSNumber(value: 1),
        ])
        let report = ProxyAuditAnalyzer.report(settings: settings)
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.pac))
        XCTAssertTrue(kinds.contains(.wpad))
        XCTAssertTrue(report.findings.first { $0.kind == .pac }?.text.contains("inline JavaScript") == true)
        XCTAssertTrue(report.findings.first { $0.kind == .wpad }?.text.contains("cannot check") == true)
    }

    func testScopedSupplementalAndPerAppEntriesAreNamedNotCollapsed() {
        let settings = ProxySettingsParser.parse([
            "HTTPEnable": NSNumber(value: 1), "HTTPProxy": "proxy.local", "HTTPPort": NSNumber(value: 8080),
        ])
        let report = ProxyAuditAnalyzer.report(
            settings: settings, scoped: ["en0": settings],
            supplemental: [ProxySupplementalSettings(domains: ["corp.example"], settings: settings)],
            servicesCount: 2)
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.scoped))
        XCTAssertTrue(kinds.contains(.supplemental))
        XCTAssertTrue(kinds.contains(.perApp))
        XCTAssertEqual(report.settings.enabledCount, 1)
    }
}
