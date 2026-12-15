import XCTest
import LanFiCore

final class DiagnosticsTests: XCTestCase {

    func testScoringThresholds() {
        XCTAssertEqual(DiagnosticScoring.signalStatus(rssi: -50), .pass)
        XCTAssertEqual(DiagnosticScoring.signalStatus(rssi: -70), .warning)
        XCTAssertEqual(DiagnosticScoring.signalStatus(rssi: -85), .fail)
        XCTAssertEqual(DiagnosticScoring.securityStatus("WPA3 Personal"), .pass)
        XCTAssertEqual(DiagnosticScoring.securityStatus("WPA2 Personal"), .warning)
        XCTAssertEqual(DiagnosticScoring.securityStatus("Open"), .fail)
        XCTAssertEqual(DiagnosticScoring.latencyStatus(nil), .fail)
        XCTAssertEqual(
            DiagnosticScoring.overall([
                check(status: .pass),
                check(status: .warning),
            ]),
            .warning
        )
        XCTAssertEqual(
            DiagnosticScoring.overall([
                check(status: .pass),
                check(status: .fail),
            ]),
            .fail
        )
    }

    func testEngineBuildsFullReportWithInjectedTransport() async throws {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let transport = FakeTransport(
            ping: PingResult(
                transmitted: 4,
                received: 4,
                packetLossPercent: 0,
                minMilliseconds: 5,
                averageMilliseconds: 12,
                maxMilliseconds: 20,
                standardDeviationMilliseconds: 2
            ),
            dns: DNSResult(host: "captive.apple.com", addresses: ["17.253.144.10"], milliseconds: 24),
            http: HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "https://captive.apple.com/hotspot-detect.html"),
                bodyPrefix: "<HTML><BODY>Success</BODY></HTML>",
                milliseconds: 80
            )
        )
        let engine = NetworkDiagnosticsEngine(
            transport: transport, snapshotProvider: { snapshot }, timingProbe: { _ in nil })
        let report = await engine.run()

        XCTAssertEqual(report.overall, .pass)
        XCTAssertEqual(report.failedCount, 0)
        XCTAssertFalse(report.checks.isEmpty)
        XCTAssertTrue(report.checks.contains { $0.id == "gateway" && $0.status == .pass })
        XCTAssertTrue(report.checks.contains { $0.id == "dns" && $0.status == .pass })
        XCTAssertTrue(report.checks.contains { $0.id == "internet" && $0.status == .pass })
        XCTAssertTrue(report.checks.contains { $0.id == "wifi-signal" && $0.status == .pass })
    }

    func testEngineReportsOfflineNetwork() async {
        let snapshot = LinkSnapshot(
            interfaceName: "en0",
            ssid: nil,
            bssid: nil,
            powerOn: true,
            serviceActive: false,
            rssi: nil,
            noise: nil,
            snr: nil,
            transmitRateMbps: nil,
            channel: nil,
            band: nil,
            widthMHz: nil,
            security: nil,
            ipv4Addresses: [],
            ipv6Addresses: [],
            router: nil,
            dnsServers: []
        )
        let engine = NetworkDiagnosticsEngine(
            transport: FakeTransport(ping: nil, dns: nil, http: nil),
            snapshotProvider: { snapshot },
            timingProbe: { _ in nil }
        )
        let report = await engine.run()
        XCTAssertEqual(report.overall, .fail)
        XCTAssertTrue(report.checks.contains { $0.id == "wifi-link" && $0.status == .fail })
        XCTAssertTrue(report.checks.contains { $0.id == "ipv4" && $0.status == .fail })
        XCTAssertTrue(report.checks.contains { $0.id == "dns" && $0.status == .fail })
    }

    func testPathVerdictBlamesTheFirstFailedLayer() async {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let transport = FakeTransport(
            ping: PingResult(
                transmitted: 4, received: 4, packetLossPercent: 0,
                minMilliseconds: 5, averageMilliseconds: 12, maxMilliseconds: 20,
                standardDeviationMilliseconds: 2),
            dns: DNSResult(host: "captive.apple.com", addresses: ["17.253.144.10"], milliseconds: 20),
            http: HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "https://captive.apple.com/hotspot-detect.html"),
                bodyPrefix: "<HTML><BODY>Success</BODY></HTML>", milliseconds: 80)
        )
        // Link, router and provider are fine; only the server is slow.
        let engine = NetworkDiagnosticsEngine(
            transport: transport, snapshotProvider: { snapshot },
            timingProbe: { _ in
                HTTPTimings(
                    dns: 0.02, tcpConnect: 0.02, tlsHandshake: 0.05,
                    timeToFirstByte: 2.5, networkProtocol: "h2")
            })
        let report = await engine.run()
        let diagnosis = try? XCTUnwrap(report.pathDiagnosis)

        XCTAssertEqual(diagnosis?.owner, .server)
        XCTAssertEqual(diagnosis?.firstFailure, .server)
    }

    func testPathVerdictWithoutTimingsLeavesLayersUnchecked() async {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let transport = FakeTransport(
            ping: PingResult(
                transmitted: 4, received: 4, packetLossPercent: 0,
                minMilliseconds: 5, averageMilliseconds: 12, maxMilliseconds: 20,
                standardDeviationMilliseconds: 2),
            dns: DNSResult(host: "captive.apple.com", addresses: ["17.253.144.10"], milliseconds: 20),
            http: HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "https://captive.apple.com/hotspot-detect.html"),
                bodyPrefix: "<HTML><BODY>Success</BODY></HTML>", milliseconds: 80)
        )
        let engine = NetworkDiagnosticsEngine(
            transport: transport, snapshotProvider: { snapshot }, timingProbe: { _ in nil })
        let report = await engine.run()
        let diagnosis = try? XCTUnwrap(report.pathDiagnosis)

        let unchecked = diagnosis?.checks.filter { $0.passed == nil }.map(\.layer) ?? []
        XCTAssertTrue(unchecked.contains(.dns))
        XCTAssertTrue(unchecked.contains(.server))
        XCTAssertEqual(diagnosis?.owner, .healthy)
    }

    func testCheckBuilderKeepsTheReportOrderAndWording() {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot, gateway: nil, dns: nil, http: nil, latency: nil,
            elapsedMilliseconds: 42, publicHost: "1.1.1.1")
        XCTAssertEqual(
            checks.map(\.id),
            [
                "wifi-interface", "wifi-link", "wifi-signal", "wifi-snr", "ipv6",
                "wifi-security", "ipv4", "gateway", "dns", "internet", "latency",
                "duration",
            ])
        XCTAssertEqual(checks.first { $0.id == "wifi-security" }?.detail, "Modern security")
        XCTAssertEqual(checks.first { $0.id == "duration" }?.value, "42 ms")
    }

    func testCheckBuilderWarnsWhenNoDNSServersAreConfigured() {
        var snapshot = makeSnapshot(rssi: -70, security: "WPA2 Personal")
        snapshot = LinkSnapshot(
            interfaceName: snapshot.interfaceName, ssid: snapshot.ssid, bssid: snapshot.bssid,
            powerOn: snapshot.powerOn, serviceActive: snapshot.serviceActive,
            rssi: snapshot.rssi, noise: snapshot.noise, snr: snapshot.snr,
            transmitRateMbps: snapshot.transmitRateMbps, channel: snapshot.channel,
            band: snapshot.band, widthMHz: snapshot.widthMHz, security: snapshot.security,
            ipv4Addresses: snapshot.ipv4Addresses, ipv6Addresses: snapshot.ipv6Addresses,
            router: snapshot.router, dnsServers: [])
        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot, gateway: nil, dns: nil, http: nil, latency: nil,
            elapsedMilliseconds: 10, publicHost: "1.1.1.1")
        XCTAssertTrue(checks.contains { $0.id == "dns-servers" && $0.status == .warning })
        XCTAssertEqual(checks.first { $0.id == "wifi-security" }?.detail, "WPA2 — acceptable, WPA3 preferred")
    }

    func testWorkingHTTPSCountsAsInternetWhenICMPIsBlocked() {
        var snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        snapshot = LinkSnapshot(
            interfaceName: snapshot.interfaceName, ssid: snapshot.ssid, bssid: snapshot.bssid,
            powerOn: snapshot.powerOn, serviceActive: snapshot.serviceActive,
            rssi: snapshot.rssi, noise: snapshot.noise, snr: snapshot.snr,
            transmitRateMbps: snapshot.transmitRateMbps, channel: snapshot.channel,
            band: snapshot.band, widthMHz: snapshot.widthMHz, security: snapshot.security,
            ipv4Addresses: snapshot.ipv4Addresses, ipv6Addresses: snapshot.ipv6Addresses,
            router: snapshot.router, dnsServers: snapshot.dnsServers)
        let lostPing = PingResult(
            transmitted: 3, received: 0, packetLossPercent: 100, minMilliseconds: nil,
            averageMilliseconds: nil, maxMilliseconds: nil,
            standardDeviationMilliseconds: nil)
        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot, gateway: lostPing,
            dns: DNSResult(host: "captive.apple.com", addresses: ["17.253.144.10"], milliseconds: 20),
            http: HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "https://captive.apple.com/hotspot-detect.html"),
                bodyPrefix: "<HTML><BODY>Success</BODY></HTML>", milliseconds: 40),
            latency: nil, elapsedMilliseconds: 60, publicHost: "1.1.1.1")

        XCTAssertEqual(checks.first { $0.id == "gateway" }?.status, .pass)
        XCTAssertEqual(checks.first { $0.id == "latency" }?.status, .pass)
        XCTAssertEqual(checks.first { $0.id == "latency" }?.value, "40 ms HTTPS")
        XCTAssertEqual(
            checks.first { $0.id == "latency" }?.detail,
            "1.1.1.1 did not answer ICMP · HTTPS completed in 40 ms")

        let report = DiagnosticsReport(
            id: UUID().uuidString, startedAt: Date(), finishedAt: Date(), snapshot: snapshot,
            checks: checks)
        XCTAssertEqual(report.verdict, .healthy)
    }

    func testICMPFailureWithoutAWorkingWebStillPointsAtTheRouter() {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let lostPing = PingResult(
            transmitted: 3, received: 0, packetLossPercent: 100, minMilliseconds: nil,
            averageMilliseconds: nil, maxMilliseconds: nil,
            standardDeviationMilliseconds: nil)
        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot, gateway: lostPing, dns: nil, http: nil, latency: lostPing,
            elapsedMilliseconds: 10, publicHost: "1.1.1.1")

        XCTAssertEqual(checks.first { $0.id == "gateway" }?.status, .fail)
        XCTAssertEqual(checks.first { $0.id == "latency" }?.status, .fail)
        let report = DiagnosticsReport(
            id: UUID().uuidString, startedAt: Date(), finishedAt: Date(), snapshot: snapshot,
            checks: checks)
        XCTAssertEqual(report.verdict, .router)
    }

    func testCaptivePortalIsNotReportedAsHealthy() {
        let snapshot = makeSnapshot(rssi: -52, security: "WPA3 Personal")
        let okPing = PingResult(
            transmitted: 3, received: 3, packetLossPercent: 0, minMilliseconds: 4,
            averageMilliseconds: 6, maxMilliseconds: 8, standardDeviationMilliseconds: 1)
        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot, gateway: okPing,
            dns: DNSResult(host: "captive.apple.com", addresses: ["17.253.144.10"], milliseconds: 20),
            http: HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "http://wifi.example/login?next=captive.apple.com"),
                bodyPrefix: "<HTML><BODY>Sign in to Wi-Fi</BODY></HTML>", milliseconds: 40),
            latency: okPing, elapsedMilliseconds: 60, publicHost: "1.1.1.1")

        XCTAssertEqual(checks.first { $0.id == "internet" }?.status, .fail)
        XCTAssertEqual(checks.first { $0.id == "internet" }?.value, "Captive portal")

        let report = DiagnosticsReport(
            id: UUID().uuidString, startedAt: Date(), finishedAt: Date(), snapshot: snapshot,
            checks: checks)
        XCTAssertEqual(report.verdict, .web)
    }

    // MARK: - Fixtures

    private func makeSnapshot(rssi: Int, security: String) -> LinkSnapshot {
        LinkSnapshot(
            interfaceName: "en0",
            ssid: "Test Wi-Fi",
            bssid: "00:1A:2B:11:22:33",
            powerOn: true,
            serviceActive: true,
            rssi: rssi,
            noise: -95,
            snr: rssi + 95,
            transmitRateMbps: 866,
            channel: 36,
            band: "5 GHz",
            widthMHz: 80,
            security: security,
            ipv4Addresses: ["192.168.1.42"],
            ipv6Addresses: ["fe80::1"],
            router: "192.168.1.1",
            dnsServers: ["192.168.1.1"]
        )
    }

    private func check(status: DiagnosticStatus) -> DiagnosticCheck {
        DiagnosticCheck(
            id: UUID().uuidString,
            title: "Test",
            category: .link,
            status: status,
            value: "-",
            detail: "",
            durationMilliseconds: nil
        )
    }
}

private struct FakeTransport: DiagnosticsTransport {
    let pingResult: PingResult?
    let dnsResult: DNSResult?
    let httpResult: HTTPResult?

    init(ping: PingResult?, dns: DNSResult?, http: HTTPResult?) {
        self.pingResult = ping
        self.dnsResult = dns
        self.httpResult = http
    }

    func ping(host: String, count: Int) async -> PingResult? { pingResult }
    func resolve(host: String) async -> DNSResult? { dnsResult }
    func httpCheck(url: URL) async -> HTTPResult? { httpResult }
}
