import LanFiCore
import XCTest

@MainActor
final class WhoisToolModelTests: XCTestCase {
    private actor Gate {
        private(set) var started = 0
        private var continuations: [CheckedContinuation<Void, Never>] = []
        private var opened = false

        func enterAndWait() async {
            started += 1
            if opened { return }
            await withCheckedContinuation { continuations.append($0) }
        }

        func open() {
            opened = true
            let pending = continuations
            continuations = []
            for continuation in pending { continuation.resume() }
        }
    }

    private final class Box: @unchecked Sendable {
        var value: Bool
        init(_ value: Bool) { self.value = value }
    }

    private func report(query: String) -> WhoisReport {
        WhoisReport(
            query: query, objectType: "domain", name: "NAME-\(query)", handle: nil,
            registrar: nil, statuses: [], events: [], nameservers: [])
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testValidationDoesNotRememberAndTrimsTarget() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let gate = Gate()
            let model = WhoisToolModel { query in
                await gate.enterAndWait()
                return self.report(query: query)
            }
            model.query = "   "
            model.run()
            XCTAssertNotNil(model.errorMessage)
            XCTAssertTrue(AnalysisTarget.shared.history.isEmpty)
            XCTAssertFalse(model.isRunning)

            model.query = "  example.com  "
            model.run()
            while await gate.started == 0 { await Task.yield() }
            await gate.open()
            await waitUntil { !model.isRunning && model.report != nil }
            XCTAssertEqual(model.report?.query, "example.com")
            XCTAssertEqual(AnalysisTarget.shared.history.first, "example.com")
        }
    }

    func testStopDropsLateSuccessAndNewRunWins() async {
        let gate = Gate()
        let hold = Box(true)
        let model = WhoisToolModel { [report] query in
            if hold.value { await gate.enterAndWait() }
            return report(query)
        }
        model.query = "first.example"
        model.run()
        while await gate.started == 0 { await Task.yield() }
        model.stop()
        hold.value = false
        model.query = "second.example"
        model.run()
        await waitUntil { !model.isRunning && model.report != nil }

        await gate.open()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.report?.query, "second.example")
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isRunning)
    }

    func testLateFailureAfterClearDoesNotSetError() async {
        let gate = Gate()
        let hold = Box(true)
        let model = WhoisToolModel { [report] query in
            if hold.value {
                await gate.enterAndWait()
                throw WhoisError.server("late failure")
            }
            return report(query)
        }
        model.query = "first.example"
        model.run()
        while await gate.started == 0 { await Task.yield() }
        model.clear()
        hold.value = false
        model.query = "second.example"
        model.run()
        await waitUntil { !model.isRunning && model.report != nil }
        await gate.open()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.report?.query, "second.example")
        XCTAssertNil(model.errorMessage)
    }
}
