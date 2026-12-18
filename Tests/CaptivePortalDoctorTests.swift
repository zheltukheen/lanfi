import XCTest

final class CaptivePortalDoctorTests: XCTestCase {
    private func probe(
        status: Int?, finalURL: String?, body: String = "", redirects: [CaptivePortalHop] = [],
        didFail: Bool = false
    ) -> CaptivePortalProbeOutcome {
        CaptivePortalProbeOutcome(
            statusCode: status, finalURL: finalURL, bodyPrefix: body, redirects: redirects,
            milliseconds: 12, didFail: didFail)
    }

    func testSuccessMarkerMeansNoPortal() {
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "http://captive.apple.com/hotspot-detect.html",
                body: "<HTML><BODY>Success</BODY></HTML>"))

        XCTAssertEqual(diagnosis.outcome, .notCaptive)
        XCTAssertNil(diagnosis.portalURL)
        XCTAssertTrue(diagnosis.findings.isEmpty)
    }

    func testRedirectToPrivatePortalShowsURLAndLocalFinding() {
        let hops = [
            CaptivePortalHop(
                url: "http://captive.apple.com/hotspot-detect.html", statusCode: 302)
        ]
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "https://192.168.1.1/login",
                body: "<html><head><title>Guest  Wi-Fi</title></head><body><form>password</form></body></html>",
                redirects: hops),
            dnsServers: ["192.168.1.1"])

        XCTAssertEqual(diagnosis.outcome, .portal)
        XCTAssertEqual(diagnosis.portalURL, "https://192.168.1.1/login")
        XCTAssertEqual(diagnosis.portalHost, "192.168.1.1")
        XCTAssertEqual(diagnosis.pageTitle, "Guest Wi-Fi")
        XCTAssertEqual(diagnosis.hops.count, 2)
        XCTAssertEqual(diagnosis.hops.first?.statusCode, 302)
        XCTAssertEqual(diagnosis.hops.last?.statusCode, 200)
        XCTAssertTrue(diagnosis.findings.map(\.kind).contains(.privatePage))
        XCTAssertTrue(diagnosis.findings.map(\.kind).contains(.securePage))
        XCTAssertTrue(diagnosis.findings.map(\.kind).contains(.signInForm))
        XCTAssertTrue(diagnosis.canOpenPortal)
    }

    func testPublicPortalAndProxyAreNamedWithoutBlamingThem() {
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "http://hotspot.example.net/login",
                body: "<html><form>login</form></html>"),
            proxy: CaptivePortalProxy(http: "proxy.example:8080", https: nil, socks: nil),
            dnsServers: ["1.1.1.1"])

        XCTAssertEqual(diagnosis.outcome, .portal)
        XCTAssertTrue(diagnosis.findings.map(\.kind).contains(.publicPage))
        let proxy = diagnosis.findings.first { $0.kind == .proxy }
        XCTAssertTrue(proxy?.text.contains("proxy.example:8080") == true)
        XCTAssertTrue(diagnosis.exportText.contains("Sign-in page: http://hotspot.example.net/login"))
    }

    func testNoDNSIsReportedSeparately() {
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 302, finalURL: "http://10.0.0.1/login",
                redirects: [
                    CaptivePortalHop(
                        url: "http://captive.apple.com/hotspot-detect.html", statusCode: 302)
                ]),
            dnsServers: [])

        XCTAssertEqual(diagnosis.outcome, .portal)
        XCTAssertTrue(diagnosis.findings.map(\.kind).contains(.noDNS))
    }

    func testFailedProbeIsUnreachableNotAPortal() {
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(status: nil, finalURL: nil, didFail: true))

        XCTAssertEqual(diagnosis.outcome, .unreachable)
        XCTAssertNil(diagnosis.portalURL)
        XCTAssertFalse(diagnosis.canOpenPortal)
    }

    func testHTTP200WithoutSuccessOrPageIsNotAClaimedPortal() {
        let diagnosis = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "http://captive.apple.com/hotspot-detect.html",
                body: "OK"))

        XCTAssertEqual(diagnosis.outcome, .unreachable)
        XCTAssertTrue(diagnosis.summary.contains("200"))
    }

    func testLocalHostClassifierCoversPrivateAndLocalNames() {
        XCTAssertTrue(CaptivePortalAnalyzer.isLocalHost("192.168.1.1"))
        XCTAssertTrue(CaptivePortalAnalyzer.isLocalHost("10.1.2.3"))
        XCTAssertTrue(CaptivePortalAnalyzer.isLocalHost("172.20.0.1"))
        XCTAssertTrue(CaptivePortalAnalyzer.isLocalHost("router"))
        XCTAssertTrue(CaptivePortalAnalyzer.isLocalHost("portal.lan"))
        XCTAssertFalse(CaptivePortalAnalyzer.isLocalHost("hotspot.example.net"))
        XCTAssertFalse(CaptivePortalAnalyzer.isLocalHost("8.8.8.8"))
    }

    func testPageTitleCollapsesWhitespaceAndHandlesNoTitle() {
        XCTAssertEqual(
            CaptivePortalAnalyzer.pageTitle(in: "<TITLE>\n  Sign in\tnow </TITLE>"), "Sign in now")
        XCTAssertNil(CaptivePortalAnalyzer.pageTitle(in: "<html><body>no title</body></html>"))
    }

    func testMCPPayloadCarriesSignInPageAndNullsWhenAbsent() {
        let portal = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "http://192.168.1.1/login",
                body: "<html><title>Login</title><form>password</form></html>"),
            dnsServers: ["192.168.1.1"])
        let payload = MCPToolkit.captivePortalPayload(portal)

        XCTAssertEqual(payload["outcome"] as? String, "portal")
        XCTAssertEqual(payload["portalURL"] as? String, "http://192.168.1.1/login")
        XCTAssertEqual(payload["pageTitle"] as? String, "Login")
        XCTAssertEqual(payload["canOpenPortal"] as? Bool, true)
        XCTAssertFalse((payload["hops"] as? [[String: Any]])?.isEmpty ?? true)

        let healthy = CaptivePortalAnalyzer.analyze(
            probe: probe(
                status: 200, finalURL: "http://captive.apple.com/hotspot-detect.html",
                body: "<HTML><BODY>Success</BODY></HTML>"))
        let healthyPayload = MCPToolkit.captivePortalPayload(healthy)
        XCTAssertEqual(healthyPayload["outcome"] as? String, "notCaptive")
        XCTAssertTrue(healthyPayload["portalURL"] is NSNull)
        XCTAssertEqual(healthyPayload["canOpenPortal"] as? Bool, false)
    }
}
