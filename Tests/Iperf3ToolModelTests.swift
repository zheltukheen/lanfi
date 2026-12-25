import LanFiCore
import XCTest

@MainActor
final class Iperf3ToolModelTests: XCTestCase {
    private actor FakeRunner: Iperf3Running {
        struct Call: Sendable {
            let host: String
            let port: UInt16
            let duration: Int
            let direction: Iperf3Direction
        }

        private(set) var calls: [Call] = []
        private var continuations: [CheckedContinuation<Iperf3Report, Error>] = []
        private var hold = false

        func setHold(_ value: Bool) { hold = value }

        func run(
            host: String,
            port: UInt16,
            durationSeconds: Int,
            direction: Iperf3Direction
        ) async throws -> Iperf3Report {
            calls.append(Call(host: host, port: port, duration: durationSeconds, direction: direction))
            if hold {
                return try await withCheckedThrowingContinuation { continuation in
                    continuations.append(continuation)
                }
            }
            return Self.report(host: host, port: port, direction: direction)
        }

        static func report(
            host: String, port: UInt16, direction: Iperf3Direction
        ) -> Iperf3Report {
            Iperf3Report(
                host: host, port: port, direction: direction,
                sentMegabitsPerSecond: 100, receivedMegabitsPerSecond: 90,
                summaryMegabitsPerSecond: 95, intervals: [], durationSeconds: 1,
                testedAt: Date(timeIntervalSince1970: 1_700_000_000))
        }

        func complete(host: String, port: UInt16) {
            let pending = continuations
            continuations = []
            for continuation in pending {
                continuation.resume(returning: Self.report(host: host, port: port, direction: .upload))
            }
        }

        func fail(_ error: Error) {
            let pending = continuations
            continuations = []
            for continuation in pending {
                continuation.resume(throwing: error)
            }
        }
    }

    private func makeStore() -> (Iperf3HistoryStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("iperf3-model-\(UUID().uuidString).json")
        return (Iperf3HistoryStore(fileURL: url), url)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testConflictingPortUpdatesFieldAndRequiresConfirmation() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let runner = FakeRunner()
            let (store, url) = makeStore()
            defer { try? FileManager.default.removeItem(at: url) }
            let model = Iperf3ToolModel(runner: runner, historyStore: store)
            model.host = "example.test:8443"
            model.portText = "443"
            model.duration = 5
            model.direction = .download
            model.run()

            XCTAssertEqual(model.portText, "8443")
            XCTAssertNotNil(model.errorMessage)
            XCTAssertFalse(model.isRunning)
            let before = await runner.calls
            XCTAssertTrue(before.isEmpty)
            XCTAssertTrue(model.history.isEmpty)

            model.run()
            await waitUntil { !model.isRunning && model.report != nil }
            let calls = await runner.calls
            XCTAssertEqual(calls.count, 1)
            XCTAssertEqual(calls.first?.host, "example.test")
            XCTAssertEqual(calls.first?.port, 8443)
            XCTAssertEqual(calls.first?.duration, 5)
            XCTAssertEqual(calls.first?.direction, .download)
            XCTAssertEqual(model.report?.host, "example.test")
            XCTAssertEqual(model.report?.port, 8443)
            XCTAssertEqual(model.history.count, 1)
            XCTAssertEqual(model.history.first?.host, "example.test")
            XCTAssertEqual(model.history.first?.port, 8443)
            XCTAssertEqual(try store.load().count, 1)
            XCTAssertEqual(AnalysisTarget.shared.history.first, "example.test:8443")
        }
    }

    func testIPv6EndpointIsRememberedBracketed() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let runner = FakeRunner()
            let (store, url) = makeStore()
            defer { try? FileManager.default.removeItem(at: url) }
            let model = Iperf3ToolModel(runner: runner, historyStore: store)
            model.host = "[2001:db8::1]:5201"
            model.portText = "5201"
            model.run()
            await waitUntil { !model.isRunning && model.report != nil }
            XCTAssertEqual(model.report?.host, "2001:db8::1")
            XCTAssertEqual(model.report?.port, 5201)
            XCTAssertEqual(AnalysisTarget.shared.history.first, "[2001:db8::1]:5201")
        }
    }

    func testInvalidPortsAreRejectedWithoutStartingRunner() async {
        let runner = FakeRunner()
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = Iperf3ToolModel(runner: runner, historyStore: store)
        model.host = "example.test"
        for port in ["", "0", "65536", "abc"] {
            model.portText = port
            model.run()
            XCTAssertNotNil(model.errorMessage, "port \(port)")
            XCTAssertFalse(model.isRunning)
        }
        let calls = await runner.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertTrue(model.history.isEmpty)
    }

    func testStoppedRunIsNotRecordedAndLateResultIsDropped() async {
        let runner = FakeRunner()
        await runner.setHold(true)
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = Iperf3ToolModel(runner: runner, historyStore: store)
        model.host = "first.test"
        model.portText = "5201"
        model.run()
        while await runner.calls.isEmpty { await Task.yield() }
        model.stop()
        await runner.setHold(false)
        model.host = "second.test"
        model.portText = "5202"
        model.run()
        await waitUntil { !model.isRunning && model.report != nil }

        await runner.complete(host: "first.test", port: 5201)
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.report?.host, "second.test")
        XCTAssertEqual(model.report?.port, 5202)
        XCTAssertEqual(model.history.count, 1)
        XCTAssertEqual(model.history.first?.host, "second.test")
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isRunning)
    }

    func testLateFailureDoesNotOverwriteNewRun() async {
        let runner = FakeRunner()
        await runner.setHold(true)
        let (store, url) = makeStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = Iperf3ToolModel(runner: runner, historyStore: store)
        model.host = "first.test"
        model.run()
        while await runner.calls.isEmpty { await Task.yield() }
        model.clear()
        XCTAssertFalse(model.isRunning)
        await runner.setHold(false)
        model.host = "second.test"
        model.run()
        await waitUntil { !model.isRunning && model.report != nil }
        await runner.fail(Iperf3Error.failed("late failure"))
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.report?.host, "second.test")
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.history.count, 1)
        XCTAssertEqual(model.history.first?.host, "second.test")
    }

    func testSavedServerUsesNormalizedEndpoint() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let runner = FakeRunner()
            let (store, url) = makeStore()
            defer { try? FileManager.default.removeItem(at: url) }
            let suite = "Iperf3ToolModelTests.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = Iperf3ToolModel(
                runner: runner, historyStore: store, defaults: defaults)
            model.host = "https://example.test:8443/"
            model.portText = "443"
            model.saveCurrentServer()
            XCTAssertEqual(model.portText, "8443")
            XCTAssertNotNil(model.errorMessage)
            XCTAssertTrue(model.savedServers.isEmpty)

            model.saveCurrentServer()
            XCTAssertEqual(model.savedServers.first?.host, "example.test")
            XCTAssertEqual(model.savedServers.first?.port, 8443)
            XCTAssertEqual(AnalysisTarget.shared.history.first, "example.test:8443")
        }
    }
}
