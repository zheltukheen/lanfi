import XCTest

final class PathReportExporterTests: XCTestCase {
    func testReportCarriesTheVerdictLayersAndEveryCheck() {
        let report = makeReport()

        let html = PathReportExporter.html(for: report)

        XCTAssertTrue(html.contains("Internet path report"))
        XCTAssertTrue(html.contains("Where the problem is"))
        XCTAssertTrue(html.contains("Your provider"))
        XCTAssertTrue(html.contains("DNS resolver check"))
        XCTAssertTrue(html.contains("7 ms"))
        XCTAssertTrue(html.contains("Not measured"))
    }

    func testReportEscapesTextAndRunsNoScript() {
        let report = makeReport(ssid: "<script>alert(1)</script>")

        let html = PathReportExporter.html(for: report)

        XCTAssertTrue(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
        XCTAssertFalse(html.contains("<script>alert(1)</script>"))
        XCTAssertFalse(html.contains("<script"))
    }

    func testReportWithoutAPathVerdictSaysSo() {
        let report = makeReport(includeDiagnosis: false)

        let html = PathReportExporter.html(for: report)

        XCTAssertTrue(html.contains("This run has no layered path verdict."))
    }

    func testHistoryRowsShowEveryRun() {
        let older = makeReport(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let newer = makeReport(startedAt: Date(timeIntervalSince1970: 1_700_000_600))

        let html = PathReportExporter.html(for: newer, history: [older, newer])

        XCTAssertTrue(html.contains("Timeline"))
        XCTAssertEqual(html.components(separatedBy: "<td>Internet Check</td>").count - 1, 2)
        XCTAssertEqual(html.components(separatedBy: ">all passed<").count - 1, 2)
    }

    func testTimelineInterleavesMonitorEventsWithRuns() {
        let run = makeReport(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let event = MonitorEvent(
            at: Date(timeIntervalSince1970: 1_700_000_000), kind: .roamed,
            bssid: "AA:BB:CC:DD:EE:FF", ssid: "Lab", detail: "Roamed from A to B")

        let html = PathReportExporter.html(for: run, history: [run], wifiEvents: [event])

        XCTAssertTrue(html.contains("Roamed from A to B"))
        let runIndex = html.range(of: "<td>Internet Check</td>")?.lowerBound
        XCTAssertNotNil(runIndex)
    }

    func testMonitorEventsAreFilteredAroundTheRuns() {
        let run = makeReport(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let near = MonitorEvent(
            at: Date(timeIntervalSince1970: 1_700_000_600), kind: .disconnected, bssid: "",
            ssid: "", detail: "near")
        let far = MonitorEvent(
            at: Date(timeIntervalSince1970: 1_600_000_000), kind: .disconnected, bssid: "",
            ssid: "", detail: "far")

        let events = PathReportExporter.monitorEvents(around: [run], events: [far, near])

        XCTAssertEqual(events.map(\.detail), ["near"])
    }

    private func makeReport(
        ssid: String = "Lab Wi-Fi",
        includeDiagnosis: Bool = true,
        startedAt: Date = Date()
    ) -> DiagnosticsReport {
        let snapshot = LinkSnapshot(
            interfaceName: "en0",
            ssid: ssid,
            bssid: "AA:BB:CC:DD:EE:FF",
            powerOn: true,
            serviceActive: true,
            rssi: -52,
            noise: -90,
            snr: 38,
            transmitRateMbps: 866,
            channel: 44,
            band: "5 GHz",
            widthMHz: 80,
            security: "WPA3 Personal",
            ipv4Addresses: ["192.168.1.20"],
            ipv6Addresses: [],
            router: "192.168.1.1",
            dnsServers: ["1.1.1.1"]
        )
        let check = DiagnosticCheck(
            id: "dns", title: "DNS resolver check", category: .dns, status: .pass,
            value: "7 ms", detail: "The resolver answered.", durationMilliseconds: 7
        )
        let diagnosis =
            includeDiagnosis
            ? PathDiagnoser.diagnose(
                PathSignals(rssi: -52, snr: 38, gatewayMs: 3, upstreamMs: 310, lossPercent: 5))
            : nil
        return DiagnosticsReport(
            id: UUID().uuidString, startedAt: startedAt,
            finishedAt: startedAt.addingTimeInterval(1), snapshot: snapshot, checks: [check],
            pathDiagnosis: diagnosis
        )
    }
}
