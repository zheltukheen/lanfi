import XCTest
import LanFiCore

@MainActor
final class PingToolModelTests: XCTestCase {
    private struct ImmediateProbe: PingProbing {
        func probe(host: String, sequence: Int, timeout: TimeInterval) async -> PingSample {
            PingSample(sequence: sequence, rttMilliseconds: 10)
        }
    }

    private actor GatedProbe: PingProbing {
        private(set) var started = 0
        private var continuations: [CheckedContinuation<PingSample, Never>] = []

        func probe(host: String, sequence: Int, timeout: TimeInterval) async -> PingSample {
            started += 1
            return await withCheckedContinuation { continuation in
                continuations.append(continuation)
            }
        }

        func release(rtt: Double) {
            let pending = continuations
            continuations = []
            for continuation in pending {
                continuation.resume(returning: PingSample(sequence: 1, rttMilliseconds: rtt))
            }
        }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testStatisticsKeepHostThatWasPinged() async {
        let model = PingToolModel { _, _ in ImmediateProbe() }
        model.host = "1.1.1.1"
        model.count = 2
        model.interval = 0
        model.run()
        await waitUntil { !model.isRunning && model.samples.count == 2 }
        model.host = "example.com"
        XCTAssertEqual(model.statistics?.host, "1.1.1.1")
        XCTAssertEqual(model.samples.count, 2)
    }

    func testLateSampleFromStoppedRunIsDropped() async {
        let gate = GatedProbe()
        let useGate = ToggleBox(value: true)
        let model = PingToolModel { _, _ -> any PingProbing in
            if useGate.value { return gate }
            return ImmediateProbe()
        }
        model.host = "host-a"
        model.count = 1
        model.interval = 0
        model.run()
        while await gate.started == 0 { await Task.yield() }
        model.stop()
        useGate.value = false
        model.host = "host-b"
        model.run()
        await waitUntil { !model.isRunning && model.samples.count == 1 }
        await gate.release(rtt: 999)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(model.samples.count, 1)
        XCTAssertEqual(model.statistics?.host, "host-b")
        XCTAssertEqual(model.statistics?.received, 1)
        XCTAssertEqual(model.statistics?.averageMilliseconds, 10)
    }

    func testClearRemovesSamplesAndHost() async {
        let model = PingToolModel { _, _ in ImmediateProbe() }
        model.host = "1.1.1.1"
        model.count = 1
        model.interval = 0
        model.run()
        await waitUntil { !model.isRunning && model.samples.count == 1 }
        model.clear()
        XCTAssertTrue(model.samples.isEmpty)
        XCTAssertNil(model.statistics)
        XCTAssertNil(model.runHost)
    }
}

private final class ToggleBox: @unchecked Sendable {
    var value: Bool
    init(value: Bool) { self.value = value }
}
