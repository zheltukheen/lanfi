import XCTest
import LanFiCore

@MainActor
final class DiagnosticsViewModelTests: XCTestCase {
    private final class CountingTransport: DiagnosticsTransport, @unchecked Sendable {
        private(set) var calls = 0
        let delayNanoseconds: UInt64

        init(delayNanoseconds: UInt64 = 0) {
            self.delayNanoseconds = delayNanoseconds
        }

        func ping(host: String, count: Int) async -> PingResult? {
            calls += 1
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            return nil
        }

        func resolve(host: String) async -> DNSResult? { nil }
        func httpCheck(url: URL) async -> HTTPResult? { nil }
    }

    private func makeTempDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-diagvm-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeReport(offset: Int, status: DiagnosticStatus) -> DiagnosticsReport {
        let start = Date().addingTimeInterval(Double(offset))
        let check = DiagnosticCheck(
            id: "latency", title: "Public latency", category: .performance, status: status,
            value: "12 ms", detail: "ok", durationMilliseconds: 1)
        return DiagnosticsReport(
            id: "report-\(offset)", startedAt: start, finishedAt: start.addingTimeInterval(1),
            snapshot: .empty, checks: [check])
    }

    private func makeEngine(transport: CountingTransport) -> NetworkDiagnosticsEngine {
        NetworkDiagnosticsEngine(
            transport: transport,
            snapshotProvider: { .empty },
            timingProbe: { _ in nil })
    }

    func testInitLoadsHistoryWithoutRunningAndSelectionDoesNotChangeLatest() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagnosticsHistoryStore(directory: directory)
        let old = makeReport(offset: 0, status: .fail)
        let new = makeReport(offset: 10, status: .pass)
        XCTAssertTrue(store.save([old, new]))

        let transport = CountingTransport()
        let model = DiagnosticsViewModel(
            engine: makeEngine(transport: transport), historyStore: store,
            attachEvidence: { _ in })
        XCTAssertEqual(transport.calls, 0)
        XCTAssertEqual(model.latest?.id, new.id)
        XCTAssertEqual(model.report?.id, new.id)
        XCTAssertEqual(model.overall, .pass)
        XCTAssertEqual(model.publicLatencyMilliseconds, 12)

        model.selectHistory(old)
        XCTAssertEqual(model.report?.id, old.id)
        XCTAssertTrue(model.isViewingHistory)
        XCTAssertEqual(model.latest?.id, new.id)
        XCTAssertEqual(model.overall, .pass)
        XCTAssertEqual(model.publicLatencyMilliseconds, 12)
        XCTAssertEqual(transport.calls, 0)

        model.followLatest()
        XCTAssertEqual(model.report?.id, new.id)
        XCTAssertFalse(model.isViewingHistory)
    }

    func testExplicitRunUpdatesLatestAndKeepsHistorySelection() async throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagnosticsHistoryStore(directory: directory)
        let old = makeReport(offset: 0, status: .fail)
        XCTAssertTrue(store.save([old]))

        let transport = CountingTransport()
        let model = DiagnosticsViewModel(
            engine: makeEngine(transport: transport), historyStore: store,
            attachEvidence: { _ in })
        model.selectHistory(old)
        await model.run(mode: .full)
        XCTAssertGreaterThan(transport.calls, 0)
        XCTAssertEqual(model.history.count, 2)
        XCTAssertEqual(model.latest?.mode, .full)
        XCTAssertEqual(model.history.last?.mode, .full)
        XCTAssertNotEqual(model.latest?.id, old.id)
        // A chosen history row stays selected; menus and overall use latest.
        XCTAssertEqual(model.report?.id, old.id)
        XCTAssertEqual(model.overall, model.latest?.overall)
        model.followLatest()
        XCTAssertEqual(model.report?.id, model.latest?.id)
    }

    func testCancelRunDropsStaleResultAndClearResetsLatest() async throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagnosticsHistoryStore(directory: directory)
        let old = makeReport(offset: 0, status: .fail)
        XCTAssertTrue(store.save([old]))

        let transport = CountingTransport(delayNanoseconds: 150_000_000)
        let model = DiagnosticsViewModel(
            engine: makeEngine(transport: transport), historyStore: store,
            attachEvidence: { _ in })
        let runTask = Task { await model.run() }
        while !model.isRunning { await Task.yield() }
        model.cancelRun()
        await runTask.value
        XCTAssertFalse(model.isRunning)
        XCTAssertEqual(model.latest?.id, old.id)
        XCTAssertEqual(model.history.count, 1)

        model.clearHistory()
        XCTAssertNil(model.latest)
        XCTAssertNil(model.report)
        XCTAssertNil(model.selectedID)
        XCTAssertTrue(model.history.isEmpty)
    }
}
