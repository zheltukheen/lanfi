import XCTest

final class PathTimelineTests: XCTestCase {
    func testPointsFollowRunOrderAndKeepMeasuredNumbers() {
        let older = makeReport(offset: 0, signals: PathSignals(rssi: -55, gatewayMs: 4, dnsMs: 12))
        let newer = makeReport(
            offset: 60,
            signals: PathSignals(rssi: -71, gatewayMs: 5, upstreamMs: 240, lossPercent: 6))

        let points = PathTimeline.points(from: [newer, older])

        XCTAssertEqual(points.map(\.id), [older.id, newer.id])
        XCTAssertEqual(points[0].rssi, -55)
        XCTAssertEqual(points[0].gatewayMs, 4)
        XCTAssertEqual(points[0].dnsMs, 12)
        XCTAssertNil(points[0].tlsMs)
        XCTAssertEqual(points[1].owner, .isp)
        XCTAssertEqual(points[1].upstreamMs, 240)
    }

    func testReportWithoutSignalsStillShowsTheSnapshotSignal() {
        let report = makeReport(offset: 0, signals: nil, snapshotRSSI: -63)

        let points = PathTimeline.points(from: [report])

        XCTAssertEqual(points.count, 1)
        XCTAssertEqual(points[0].rssi, -63)
        XCTAssertNil(points[0].gatewayMs)
        XCTAssertEqual(points[0].owner, .unknown)
    }

    func testFailedChecksAreCounted() {
        let report = DiagnosticsReport(
            id: "run", startedAt: Date(), finishedAt: Date(),
            snapshot: .empty,
            checks: [
                DiagnosticCheck(
                    id: "a", title: "Gateway", category: .network, status: .fail,
                    value: "—", detail: "no answer", durationMilliseconds: nil),
                DiagnosticCheck(
                    id: "b", title: "DNS", category: .dns, status: .warning,
                    value: "120 ms", detail: "slow", durationMilliseconds: nil),
            ])

        let point = PathTimeline.points(from: [report]).first

        XCTAssertEqual(point?.failedChecks, 1)
        XCTAssertEqual(point?.warningChecks, 1)
    }

    func testMergedTimelineOrdersRunsAndEventsTogether() {
        let run = makeReport(offset: 0, signals: PathSignals(rssi: -60, gatewayMs: 4))
        let early = MonitorEvent(
            at: Date(timeIntervalSince1970: 1_699_999_900), kind: .roamed, bssid: "",
            ssid: "", detail: "early")
        let late = MonitorEvent(
            at: Date(timeIntervalSince1970: 1_700_000_100), kind: .disconnected, bssid: "",
            ssid: "", detail: "late")

        let entries = PathTimeline.merged(history: [run], events: [late, early])

        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries.map(\.at), entries.map(\.at).sorted())
        guard case .event(let kind, let detail) = entries.first?.source else {
            return XCTFail("expected the early event first")
        }
        XCTAssertEqual(kind, MonitorEventKind.roamed.title)
        XCTAssertEqual(detail, "early")
    }

    private func makeReport(
        offset: TimeInterval, signals: PathSignals?, snapshotRSSI: Int? = nil
    ) -> DiagnosticsReport {
        let start = Date(timeIntervalSince1970: 1_700_000_000 + offset)
        let snapshot = LinkSnapshot(
            interfaceName: "en0", ssid: "Lab", bssid: nil, powerOn: true,
            serviceActive: true, rssi: snapshotRSSI, noise: nil, snr: nil,
            transmitRateMbps: nil, channel: nil, band: nil, widthMHz: nil,
            security: nil, ipv4Addresses: [], ipv6Addresses: [], router: nil,
            dnsServers: [])
        var diagnosis: PathDiagnosis? = nil
        if let signals {
            var built = PathDiagnoser.diagnose(signals)
            built.signals = signals
            diagnosis = built
        }
        return DiagnosticsReport(
            id: "run-\(Int(offset))", startedAt: start,
            finishedAt: start.addingTimeInterval(1), snapshot: snapshot, checks: [],
            pathDiagnosis: diagnosis)
    }
}
