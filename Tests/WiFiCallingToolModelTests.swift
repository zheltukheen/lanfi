import LanFiCore
import XCTest

@MainActor
final class WiFiCallingToolModelTests: XCTestCase {
    private actor ResolverGate {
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

    private func results(for hosts: [String]) -> [WiFiCallingDNSResult] {
        hosts.map {
            WiFiCallingDNSResult(
                host: $0, addresses: ["203.0.113.1"], elapsedMilliseconds: 5, error: nil)
        }
    }

    func testResultStaysLabelledWithCapturedCarrierWhenPickerChanges() async {
        let gate = ResolverGate()
        let hold = Box(true)
        let model = WiFiCallingToolModel { [results] hosts in
            if hold.value { await gate.enterAndWait() }
            return results(hosts)
        }
        let carrierA = model.carrier!
        model.check()
        while await gate.started == 0 { await Task.yield() }
        XCTAssertTrue(model.isChecking)

        // Switch to another carrier while the check for A is still waiting.
        model.presetID = WiFiCallingCarrier.presets[1].id
        XCTAssertNil(model.resultCarrier)

        await gate.open()
        for _ in 0..<100 {
            if !model.isChecking { break }
            await Task.yield()
        }
        XCTAssertFalse(model.isChecking)
        XCTAssertEqual(model.resultCarrier, carrierA)
        XCTAssertEqual(model.results.count, carrierA.hosts.count)
        XCTAssertNotNil(model.checkedAt)
    }

    func testCreatingTheModelDoesNotStartACheck() async {
        let gate = ResolverGate()
        let model = WiFiCallingToolModel { hosts in
            await gate.enterAndWait()
            return []
        }
        for _ in 0..<10 { await Task.yield() }
        let started = await gate.started
        XCTAssertEqual(started, 0)
        XCTAssertFalse(model.isChecking)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.resultCarrier)
    }

    func testInvalidCustomCarrierDoesNotRun() async {
        let gate = ResolverGate()
        let model = WiFiCallingToolModel { hosts in
            await gate.enterAndWait()
            return []
        }
        model.useCustom = true
        model.customMCC = "262"
        model.customMNC = "1"
        XCTAssertNil(model.carrier)
        model.check()
        for _ in 0..<10 { await Task.yield() }
        let started = await gate.started
        XCTAssertEqual(started, 0)
        XCTAssertFalse(model.isChecking)
        XCTAssertNil(model.resultCarrier)

        model.customMNC = "01"
        XCTAssertNotNil(model.carrier)
    }

    func testClearDropsLateResult() async {
        let gate = ResolverGate()
        let model = WiFiCallingToolModel { [results] hosts in
            await gate.enterAndWait()
            return results(hosts)
        }
        model.check()
        while await gate.started == 0 { await Task.yield() }
        model.clearResults()
        await gate.open()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.resultCarrier)
        XCTAssertFalse(model.isChecking)
    }
}
