import XCTest
import LanFiCore

private final class ControlledReplies<Value: Sendable>: Sendable {
    let requests: AsyncStream<CheckedContinuation<Value, Never>>
    private let pending: AsyncStream<CheckedContinuation<Value, Never>>.Continuation

    init() {
        (requests, pending) = AsyncStream.makeStream()
    }

    func wait() async -> Value {
        await withCheckedContinuation { pending.yield($0) }
    }
}

private struct ControlledTrace: TracerouteRunning {
    let replies = ControlledReplies<TracerouteReport>()

    func trace(
        host: String, maxHops: Int, waitSeconds: Int, probes: Int, resolveNames: Bool
    ) async throws -> TracerouteReport {
        await replies.wait()
    }
}

@MainActor
final class ToolCancellationTests: XCTestCase {
    private func targets() -> AnalysisTarget {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return AnalysisTarget(defaults: defaults)
    }

    func testMTRStopDropsLateReportDuringReplacement() async {
        let runner = ControlledTrace()
        var requests = runner.replies.requests.makeAsyncIterator()
        let model = MTRToolModel(runner: runner, targets: targets())
        model.rounds = 1
        model.host = "a.example"
        let first = model.run()
        let a = await requests.next()
        model.stop()
        model.host = "b.example"
        let second = model.run()
        let b = await requests.next()
        a?.resume(returning: TracerouteReport(host: "a.example", hops: [], startedAt: Date()))
        await first?.value
        XCTAssertTrue(model.isRunning)
        XCTAssertNil(model.report)
        b?.resume(returning: TracerouteReport(host: "b.example", hops: [], startedAt: Date()))
        await second?.value
        XCTAssertEqual(model.report?.host, "b.example")
        XCTAssertFalse(model.isRunning)
    }

    func testTraceClearDropsLateResult() async {
        let runner = ControlledTrace()
        var requests = runner.replies.requests.makeAsyncIterator()
        let model = TracerouteToolModel(runner: runner, targets: targets())
        model.host = "a.example"
        let task = model.run()
        let reply = await requests.next()
        model.clear()
        reply?.resume(returning: TracerouteReport(host: "a.example", hops: [], startedAt: Date()))
        await task?.value
        XCTAssertNil(model.result)
        XCTAssertFalse(model.isRunning)
        XCTAssertNil(model.errorMessage)
    }

    func testNATStopPreservesNewReportWhenOldReplyArrivesLast() async {
        let replies = ControlledReplies<NATReport>()
        var requests = replies.requests.makeAsyncIterator()
        let model = NATToolModel { _ in await replies.wait() }
        let first = model.run()
        let a = await requests.next()
        model.stop()
        let second = model.run()
        let b = await requests.next()
        let report = NATReport(
            localEndpoint: STUNEndpoint(address: "192.0.2.2", port: 1234),
            probes: [], mapping: .unknown, filtering: .unknown)
        b?.resume(returning: report)
        await second?.value
        a?.resume(
            returning: NATReport(
                localEndpoint: STUNEndpoint(address: "192.0.2.1", port: 1234),
                probes: [], mapping: .unknown, filtering: .unknown))
        await first?.value
        XCTAssertEqual(model.report, report)
        XCTAssertFalse(model.isRunning)
    }
}
