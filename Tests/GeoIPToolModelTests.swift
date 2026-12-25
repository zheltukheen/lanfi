import LanFiCore
import XCTest

@MainActor
final class GeoIPToolModelTests: XCTestCase {
    private actor Recorder {
        private(set) var calls: [String?] = []
        func record(_ query: String?) { calls.append(query) }
    }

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

    private func makeReport(query: String, ip: String = "203.0.113.1") -> GeoIPReport {
        GeoIPReport(
            query: query, ip: ip, type: "IPv4", continent: "", country: "",
            countryCode: "", flag: "", region: "", city: "", latitude: 0, longitude: 0,
            asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testEmptyQueryDoesNotRunAndDoesNotRemember() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let recorder = Recorder()
            let model = GeoIPToolModel { query in
                await recorder.record(query)
                return self.makeReport(query: query ?? "My IP")
            }
            for value in ["", "   "] {
                model.query = value
                model.run()
                XCTAssertNotNil(model.errorMessage)
                XCTAssertFalse(model.isRunning)
            }
            let calls = await recorder.calls
            XCTAssertTrue(calls.isEmpty)
            XCTAssertTrue(AnalysisTarget.shared.history.isEmpty)
        }
    }

    func testMyIPIsSpecialModeAndDoesNotRemember() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let recorder = Recorder()
            let model = GeoIPToolModel { query in
                await recorder.record(query)
                return self.makeReport(query: query ?? "My IP")
            }
            model.query = "example.com"
            model.run(myIP: true)
            await waitUntil { !model.isRunning && model.report != nil }
            let calls = await recorder.calls
            XCTAssertEqual(calls, [nil])
            XCTAssertTrue(model.lastWasMyIP)
            XCTAssertEqual(model.report?.query, "My IP")
            XCTAssertTrue(AnalysisTarget.shared.history.isEmpty)
        }
    }

    func testRegularQueryRemembersTrimmedTargetAndLeavesMyIPMode() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let recorder = Recorder()
            let model = GeoIPToolModel { query in
                await recorder.record(query)
                return self.makeReport(query: query ?? "My IP")
            }
            model.query = "  example.com  "
            model.run()
            await waitUntil { !model.isRunning && model.report != nil }
            XCTAssertFalse(model.lastWasMyIP)
            XCTAssertEqual(model.report?.query, "example.com")
            XCTAssertEqual(AnalysisTarget.shared.history.first, "example.com")
        }
    }

    func testStopDropsLateResultAndFailure() async {
        let gate = Gate()
        let hold = Box(true)
        let model = GeoIPToolModel { query in
            if hold.value {
                await gate.enterAndWait()
                if query == "late.example" {
                    throw GeoIPError.lookupFailed("late failure")
                }
            }
            return self.makeReport(query: query ?? "My IP")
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
        let model = GeoIPToolModel { query in
            if hold.value {
                await gate.enterAndWait()
                throw GeoIPError.lookupFailed("late failure")
            }
            return self.makeReport(query: query ?? "My IP")
        }
        model.query = "first.example"
        model.run()
        while await gate.started == 0 { await Task.yield() }
        model.clear()
        XCTAssertFalse(model.lastWasMyIP)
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
