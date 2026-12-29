import XCTest
import LanFiCore

final class HTTPTrafficPresentationTests: XCTestCase {
    private let longHeaderValue = String(repeating: "very-long-header-value-", count: 40)
    private let longPath = "/" + String(repeating: "segment/", count: 80) + "end"

    private func fixture() -> String {
        let entries: [[String: Any]] = [
            [
                "startedDateTime": "2026-01-01T00:00:00.000Z", "time": 50,
                "request": [
                    "method": "GET", "url": "https://api.example.com/ok",
                    "headers": [["name": "Authorization", "value": "Bearer secret-token"]],
                    "queryString": [["name": "token", "value": "secret123"]],
                ],
                "response": [
                    "status": 200, "statusText": "OK",
                    "headers": [["name": "X-Long", "value": longHeaderValue]],
                    "content": ["size": 10, "mimeType": "text/html"],
                ],
                "timings": ["send": 5, "wait": 40, "receive": 5],
            ],
            [
                "startedDateTime": "2026-01-01T00:00:01.000Z",
                "request": [
                    "method": "POST", "url": "https://cdn.example.com/missing-time",
                    "headers": [],
                ],
                "response": [
                    "status": 404, "statusText": "Not Found", "headers": [],
                    "content": ["size": 0, "mimeType": "text/plain"],
                ],
                "timings": ["send": -1, "wait": -1, "receive": -1],
            ],
            [
                "startedDateTime": "2026-01-01T00:00:02.000Z", "time": 0,
                "request": [
                    "method": "GET", "url": "https://api.example.com" + longPath,
                    "headers": [],
                ],
                "response": [
                    "status": 500, "statusText": "Error", "headers": [],
                    "content": ["size": 0, "mimeType": "application/json"],
                ],
                "timings": ["send": -1, "wait": -1, "receive": -1],
            ],
            [
                "startedDateTime": "2026-01-01T00:00:03.000Z", "time": 20,
                "request": ["method": "GET", "url": "https://cdn.example.com/redirect", "headers": []],
                "response": [
                    "status": 302, "statusText": "Found", "headers": [],
                    "content": ["size": 0, "mimeType": "text/html"],
                ],
                "timings": ["send": 0, "wait": 20, "receive": 0],
            ],
            [
                "startedDateTime": "2026-01-01T00:00:04.000Z", "time": 15,
                "request": ["method": "GET", "url": "https://api.example.com/fail", "headers": []],
                "response": [
                    "status": 0, "statusText": "", "headers": [],
                    "content": ["size": 0, "mimeType": "text/html"],
                ],
                "timings": ["send": 1, "wait": 14, "receive": 0],
            ],
        ]
        let log: [String: Any] = [
            "version": "1.2", "creator": ["name": "Synthetic", "version": "1"],
            "entries": entries,
        ]
        let data = try! JSONSerialization.data(withJSONObject: ["log": log])
        return String(decoding: data, as: UTF8.self)
    }

    private func traffic() throws -> HARTraffic {
        try HARParser.parse(data: Data(fixture().utf8))
    }

    private func presentation(
        traffic: HARTraffic?, fileName: String = "capture.har", search: String = "",
        hostFilter: String = "", statusFilter: HARStatusFilter = .all,
        redactExports: Bool = true, selectedEntryID: String? = nil
    ) -> HTTPTrafficPresentation {
        HTTPTrafficPresentation(
            traffic: traffic, fileName: fileName, isLoading: false, errorMessage: nil,
            search: search, hostFilter: hostFilter, statusFilter: statusFilter,
            redactExports: redactExports, selectedEntryID: selectedEntryID)
    }

    func testScopeFileCountsAndExportsUseTheSameFilteredEntries() throws {
        let traffic = try traffic()
        let all = presentation(traffic: traffic)
        XCTAssertEqual(all.totalCount, 5)
        XCTAssertEqual(all.visibleCount, 5)
        XCTAssertFalse(all.isFiltered)
        XCTAssertEqual(all.scopeText, "5 requests")
        XCTAssertEqual(all.exportScopeText, "Exports include all 5 requests")
        XCTAssertEqual(all.fileNameText, "capture.har")
        XCTAssertEqual(presentation(traffic: nil, fileName: "").fileNameText, "No file open")
        XCTAssertEqual(presentation(traffic: nil, fileName: "").scopeText, "No capture loaded")

        let filtered = presentation(
            traffic: traffic, search: "api.example.com", hostFilter: "api.example.com",
            statusFilter: .serverError)
        XCTAssertTrue(filtered.isFiltered)
        XCTAssertEqual(filtered.totalCount, 5)
        XCTAssertEqual(filtered.visibleCount, 1)
        XCTAssertEqual(filtered.scopeText, "Showing 1 of 5 requests")
        XCTAssertEqual(
            filtered.exportScopeText, "Exports include 1 of 5 visible requests")
        XCTAssertEqual(filtered.entries.first?.response.status, 500)
        XCTAssertEqual(filtered.insights?.requestCount, 1)
    }

    func testSelectionChangesWithTheFilterAndNeverKeepsAStaleInspector() throws {
        let traffic = try traffic()
        let firstID = traffic.entries[0].id
        let selected = presentation(traffic: traffic, selectedEntryID: firstID)
        XCTAssertEqual(selected.selectedEntry?.host, "api.example.com")
        XCTAssertEqual(selected.selectedEntry?.response.status, 200)

        let hidden = presentation(
            traffic: traffic, hostFilter: "cdn.example.com", selectedEntryID: firstID)
        XCTAssertNil(hidden.selectedEntry)
        let redirect = presentation(traffic: traffic, statusFilter: .redirect, selectedEntryID: firstID)
        XCTAssertNil(redirect.selectedEntry)
        let visibleAgain = presentation(traffic: traffic, selectedEntryID: firstID)
        XCTAssertEqual(visibleAgain.selectedEntry?.id, firstID)
    }

    func testStatusesAreReadableWithoutColourAndLongValuesSurvive() throws {
        let traffic = try traffic()
        let rows = presentation(traffic: traffic).requestRows
        XCTAssertEqual(rows.count, 5)
        XCTAssertEqual(rows.map(\.statusClass), [.success, .clientError, .serverError, .redirect, .failed])
        XCTAssertTrue(rows[0].statusSummary.contains("200"))
        XCTAssertTrue(rows[0].statusSummary.contains("Success"))
        XCTAssertTrue(rows[1].statusSummary.contains("404"))
        XCTAssertTrue(rows[1].statusSummary.contains("Client error"))
        XCTAssertTrue(rows[2].statusSummary.contains("500"))
        XCTAssertTrue(rows[2].statusSummary.contains("Server error"))
        XCTAssertTrue(rows[4].statusSummary.contains("Failed"))
        XCTAssertEqual(rows[2].entry.request.url.count, "https://api.example.com".count + longPath.count)
        XCTAssertEqual(rows[0].entry.response.headers.first?.value, longHeaderValue)
    }

    func testMissingTimeIsNotZeroButRecordedZeroIs() throws {
        let traffic = try traffic()
        let missing = traffic.entries[1]
        XCTAssertFalse(missing.hasRecordedTiming)
        XCTAssertEqual(missing.durationLabel, "—")
        XCTAssertEqual(HTTPTrafficPresentation.totalTimingText(for: missing), "—")
        let missingRows = HTTPTrafficPresentation.timingRows(for: missing)
        XCTAssertEqual(missingRows.count, 7)
        XCTAssertTrue(missingRows.allSatisfy { !$0.isRecorded })
        XCTAssertTrue(missingRows.allSatisfy { $0.valueText == "—" })
        XCTAssertNil(missingRows[0].barFraction(maxMilliseconds: 10))

        let zero = traffic.entries[2]
        XCTAssertTrue(zero.hasRecordedTiming)
        XCTAssertEqual(zero.duration, 0)
        XCTAssertNotEqual(zero.durationLabel, "—")
        XCTAssertEqual(HTTPTrafficPresentation.totalTimingText(for: zero), "0.0 ms")

        let timed = traffic.entries[0]
        let rows = HTTPTrafficPresentation.timingRows(for: timed)
        XCTAssertEqual(rows.map(\.name), ["Blocked", "DNS", "Connect", "TLS", "Send", "Wait", "Receive"])
        XCTAssertNil(rows[0].milliseconds)
        XCTAssertEqual(rows[0].valueText, "—")
        XCTAssertEqual(rows[4].milliseconds, 5)
        XCTAssertEqual(rows[5].milliseconds, 40)
        XCTAssertEqual(try XCTUnwrap(rows[5].barFraction(maxMilliseconds: 40)), 1, accuracy: 0.001)
        XCTAssertEqual(HTTPTrafficPresentation.totalTimingText(for: timed), "50 ms")

        let onlyMissing = HARTraffic(
            version: "1.2", creator: nil, entries: [missing])
        let insights = try XCTUnwrap(
            HTTPTrafficPresentation(
                traffic: onlyMissing, fileName: "missing.har", isLoading: false,
                errorMessage: nil, search: "", hostFilter: "", statusFilter: .all,
                redactExports: true, selectedEntryID: nil
            ).insights)
        XCTAssertEqual(insights.timedRequestCount, 0)
        let view = presentation(traffic: onlyMissing)
        XCTAssertEqual(view.averageText, "—")
        XCTAssertEqual(view.p95Text, "—")
        XCTAssertEqual(view.slowestPhaseText, "—")
    }

    func testRedactionWordingIsVisibleForExportsAndCurl() throws {
        let traffic = try traffic()
        let redacted = presentation(traffic: traffic, redactExports: true)
        XCTAssertEqual(redacted.redactionBadge, "Redacted")
        XCTAssertFalse(redacted.redactionText.isEmpty)
        XCTAssertTrue(redacted.redactionText.contains("copied cURL"))

        let raw = presentation(traffic: traffic, redactExports: false)
        XCTAssertEqual(raw.redactionBadge, "Raw credentials")
        XCTAssertTrue(raw.redactionText.contains("raw credentials"))
        XCTAssertNotEqual(redacted.redactionText, raw.redactionText)
    }
}

final class Iperf3PresentationTests: XCTestCase {
    private let localDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func report(
        host: String = "example.test", port: UInt16 = 5201,
        direction: Iperf3Direction = .upload, sent: Double? = 100,
        received: Double? = 90, summary: Double? = 95, duration: Double? = 10
    ) -> Iperf3Report {
        Iperf3Report(
            host: host, port: port, direction: direction, sentMegabitsPerSecond: sent,
            receivedMegabitsPerSecond: received, summaryMegabitsPerSecond: summary,
            intervals: [], durationSeconds: duration, testedAt: localDate)
    }

    private func presentation(
        report: Iperf3Report? = nil, history: [Iperf3Measurement] = [],
        selectedHistoryID: UUID? = nil, isRunning: Bool = false,
        isInstalled: Bool = true, isInstalling: Bool = false,
        installSucceeded: Bool? = nil, errorMessage: String? = nil,
        direction: Iperf3Direction = .upload
    ) -> Iperf3ToolPresentation {
        Iperf3ToolPresentation(
            host: "draft.test", portText: "5201", direction: direction, duration: 10,
            report: report, isRunning: isRunning, isInstalled: isInstalled,
            isInstalling: isInstalling, installSucceeded: installSucceeded,
            installOutput: nil, errorMessage: errorMessage, history: history,
            selectedHistoryID: selectedHistoryID)
    }

    private func measurement(_ host: String, _ port: UInt16, _ rate: Double?) -> Iperf3Measurement {
        Iperf3Measurement(
            host: host, port: port, direction: .download, headlineMegabitsPerSecond: rate,
            testedAt: localDate)
    }

    func testDirectionLabelsAndMissingMetrics() {
        let upload = Iperf3MetricsPresentation(report: report(direction: .upload))
        XCTAssertEqual(upload.headlineTitle, Iperf3Direction.upload.title)
        XCTAssertEqual(upload.headlineText, "100 Mbps")
        XCTAssertEqual(upload.endpointText, "example.test:5201")

        let download = Iperf3MetricsPresentation(
            report: report(direction: .download, sent: 10, received: 250, summary: 130))
        XCTAssertEqual(download.headlineTitle, Iperf3Direction.download.title)
        XCTAssertEqual(download.headlineText, "250 Mbps")

        let bidirectional = Iperf3MetricsPresentation(
            report: report(direction: .bidirectional, sent: 120, received: 80, summary: 200))
        XCTAssertEqual(bidirectional.headlineTitle, Iperf3Direction.bidirectional.title)
        XCTAssertEqual(bidirectional.headlineText, "200 Mbps")

        let empty = Iperf3MetricsPresentation(
            report: report(sent: nil, received: nil, summary: nil, duration: nil))
        XCTAssertEqual(empty.headlineText, "—")
        XCTAssertEqual(empty.sentText, "—")
        XCTAssertEqual(empty.receivedText, "—")
        XCTAssertEqual(empty.durationText, "—")

        let view = presentation(
            report: report(
                direction: .download, sent: nil, received: nil, summary: nil, duration: nil),
            direction: .download)
        XCTAssertEqual(view.measuredEndpointText, "example.test:5201")
        XCTAssertEqual(view.editableEndpointText, "draft.test:5201")
        XCTAssertEqual(view.measurementStatusText, String(localized: "Done"))
        XCTAssertTrue(view.directionNote.contains("-R"))
        XCTAssertEqual(view.metrics?.headlineTitle, Iperf3Direction.download.title)
    }

    func testInstallLifecycleIsSeparateFromMeasurementStatus() {
        let missing = presentation(isInstalled: false)
        XCTAssertEqual(missing.installPhase, .missing)
        XCTAssertEqual(missing.installStatusText, String(localized: "Not installed"))
        XCTAssertEqual(missing.measurementPhase, .idle)
        XCTAssertEqual(missing.measurementStatusText, String(localized: "Ready"))

        let installing = presentation(
            isRunning: true, isInstalled: false, isInstalling: true)
        XCTAssertEqual(installing.installPhase, .installing)
        XCTAssertEqual(installing.measurementPhase, .running)

        let installFailed = presentation(isInstalled: false, installSucceeded: false)
        XCTAssertEqual(installFailed.installPhase, .failed)
        XCTAssertEqual(installFailed.installStatusText, String(localized: "Install failed"))

        let installed = presentation(isInstalled: true, installSucceeded: true)
        XCTAssertEqual(installed.installPhase, .installed)
        XCTAssertEqual(installed.installStatusText, String(localized: "Installed"))

        let failed = presentation(
            report: nil, isRunning: false, isInstalled: true, errorMessage: "iperf3 failed")
        XCTAssertEqual(failed.measurementPhase, .failed("iperf3 failed"))
        XCTAssertEqual(failed.measurementStatusText, String(localized: "Failed"))
        XCTAssertEqual(failed.installPhase, .installed)
    }

    func testHistoryGroupsAndExportFollowTheSelectedMeasurement() {
        let older = measurement("a.test", 5201, 80)
        let newer = measurement("a.test", 5201, 120)
        let other = measurement("b.test", 5202, 300)
        let view = presentation(
            report: report(host: "current.test", port: 5201, sent: 55),
            history: [older, newer, other], selectedHistoryID: newer.id)
        XCTAssertEqual(view.historyGroups.map(\.id), ["b.test:5202", "a.test:5201"])
        XCTAssertEqual(view.historyGroups[1].measurements.map(\.id), [newer.id, older.id])
        XCTAssertEqual(view.selectedMeasurement?.id, newer.id)
        XCTAssertEqual(view.resolvedHistoryID, newer.id)
        let export = view.exportText
        XCTAssertTrue(export.contains("a.test:5201"))
        XCTAssertTrue(export.contains("120.0 Mbps"))
        XCTAssertFalse(export.contains("current.test"))
        XCTAssertFalse(export.contains("b.test"))

        let withoutSelection = presentation(
            report: report(host: "current.test", port: 5201, sent: 55), history: [older, newer, other],
            selectedHistoryID: UUID())
        XCTAssertNil(withoutSelection.selectedMeasurement)
        let currentExport = withoutSelection.exportText
        XCTAssertTrue(currentExport.contains("current.test:5201"))
        XCTAssertTrue(currentExport.contains("55.0 Mbps"))
        XCTAssertTrue(presentation(history: []).exportText.isEmpty)
    }
}

@MainActor
final class E12Iperf3ModelTests: XCTestCase {
    private actor FakeRunner: Iperf3Running {
        struct Call: Sendable {
            let host: String
            let port: UInt16
            let duration: Int
            let direction: Iperf3Direction
        }

        private(set) var calls: [Call] = []
        private let result: Result<Iperf3Report, Error>
        private let delay: UInt64

        init(
            result: Result<Iperf3Report, Error> = .success(
                Iperf3Report(
                    host: "example.test", port: 5201, direction: .upload,
                    sentMegabitsPerSecond: 100, receivedMegabitsPerSecond: 90,
                    summaryMegabitsPerSecond: 95, intervals: [], durationSeconds: 1,
                    testedAt: Date(timeIntervalSince1970: 1_700_000_000))),
            delay: UInt64 = 0
        ) {
            self.result = result
            self.delay = delay
        }

        func run(
            host: String, port: UInt16, durationSeconds: Int, direction: Iperf3Direction
        ) async throws -> Iperf3Report {
            calls.append(Call(host: host, port: port, duration: durationSeconds, direction: direction))
            if delay > 0 { try await Task.sleep(nanoseconds: delay) }
            return try result.get()
        }
    }

    private func makeStore() -> (Iperf3HistoryStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("e12-iperf3-\(UUID().uuidString).json")
        return (Iperf3HistoryStore(fileURL: url), url)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testFailedExecutableReportsErrorWithoutAReport() async throws {
        let runner = FakeRunner(result: .failure(Iperf3Error.notInstalled))
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = Iperf3ToolModel(
            runner: runner, historyStore: store, executableProvider: { nil })
        XCTAssertFalse(model.isInstalled)
        model.host = "example.test"
        model.portText = "5201"
        model.run()
        await waitUntil { !model.isRunning && model.errorMessage != nil }
        XCTAssertNil(model.report)
        XCTAssertNotNil(model.errorMessage)
        let view = Iperf3ToolPresentation(
            host: model.host, portText: model.portText, direction: model.direction,
            duration: model.duration, report: model.report, isRunning: model.isRunning,
            isInstalled: model.isInstalled, isInstalling: model.isInstalling,
            installSucceeded: model.installSucceeded, installOutput: model.installOutput,
            errorMessage: model.errorMessage, history: model.history,
            selectedHistoryID: model.selectedHistoryID)
        XCTAssertEqual(view.installPhase, .missing)
        if case .failed = view.measurementPhase {
        } else {
            XCTFail("Expected a failed measurement phase")
        }
        XCTAssertFalse(model.isRunning)
        XCTAssertTrue(model.history.isEmpty)
    }

    func testUnavailableInstallerKeepsInstallSeparateFromMeasurement() async {
        let runner = FakeRunner()
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = Iperf3ToolModel(
            runner: runner, historyStore: store, executableProvider: { nil },
            installer: {
                ToolInstallResult(succeeded: false, message: "Homebrew was not found.")
            })
        model.install()
        await waitUntil { !model.isInstalling }
        XCTAssertFalse(model.isInstalled)
        XCTAssertEqual(model.installSucceeded, false)
        XCTAssertEqual(model.installOutput, "Homebrew was not found.")
        XCTAssertNil(model.report)
        XCTAssertNil(model.errorMessage)
        let view = Iperf3ToolPresentation(
            host: model.host, portText: model.portText, direction: model.direction,
            duration: model.duration, report: model.report, isRunning: model.isRunning,
            isInstalled: model.isInstalled, isInstalling: model.isInstalling,
            installSucceeded: model.installSucceeded, installOutput: model.installOutput,
            errorMessage: model.errorMessage, history: model.history,
            selectedHistoryID: model.selectedHistoryID)
        XCTAssertEqual(view.installPhase, .failed)
        XCTAssertEqual(view.measurementPhase, .idle)
        let calls = await runner.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testSavedServersCanBeSelectedAndRemovedWithoutLosingOthers() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let runner = FakeRunner()
            let (store, url) = makeStore()
            defer { try? FileManager.default.removeItem(at: url) }
            let suite = "E12Iperf3ModelTests.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = Iperf3ToolModel(
                runner: runner, historyStore: store, defaults: defaults,
                executableProvider: { "/usr/bin/iperf3" })
            model.host = "a.test"
            model.portText = "5201"
            model.saveCurrentServer()
            model.host = "b.test"
            model.portText = "5202"
            model.saveCurrentServer()
            model.host = "c.test"
            model.portText = "5203"
            model.saveCurrentServer()
            XCTAssertEqual(Set(model.savedServers.map(\.host)), ["a.test", "b.test", "c.test"])

            let second = try XCTUnwrap(model.savedServers.first { $0.host == "b.test" })
            model.applyServer(second)
            XCTAssertEqual(model.host, "b.test")
            XCTAssertEqual(model.portText, "5202")

            model.removeServer(second)
            XCTAssertEqual(Set(model.savedServers.map(\.host)), ["a.test", "c.test"])
            let reloaded = Iperf3ToolModel(
                runner: runner, historyStore: store, defaults: defaults,
                executableProvider: { "/usr/bin/iperf3" })
            XCTAssertEqual(Set(reloaded.savedServers.map(\.host)), ["a.test", "c.test"])
        }
    }
}
