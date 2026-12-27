import LanFiCore
import XCTest

@testable import LanFi

final class MTRSummaryTests: XCTestCase {
    private func hop(
        _ ttl: Int, _ address: String?, sent: Int, received: Int, average: Double? = 10,
        jitter: Double? = nil
    ) -> MTRHop {
        MTRHop(
            hop: ttl, address: address, hostname: nil, sent: sent, received: received,
            lastMilliseconds: average, bestMilliseconds: average, worstMilliseconds: average,
            averageMilliseconds: average, jitterMilliseconds: jitter)
    }

    private func report(_ hops: [MTRHop], rounds: Int = 10) -> MTRReport {
        MTRReport(host: "target.example", rounds: rounds, startedAt: Date(), hops: hops)
    }

    func testIntermediateLossDoesNotChangeAHealthyVerdict() {
        let summary = MTRSummary(
            report: report([
                hop(1, "10.0.0.1", sent: 10, received: 5, jitter: 4),
                hop(2, "203.0.113.9", sent: 10, received: 10, average: 12, jitter: 1),
            ]))

        XCTAssertEqual(summary.verdict, .healthy)
        XCTAssertEqual(summary.targetLossPercent ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(summary.worstIntermediateLossPercent ?? -1, 50, accuracy: 0.001)
        XCTAssertTrue(summary.hasIntermediateLoss)
        XCTAssertEqual(summary.targetReceived, 10)
        XCTAssertEqual(summary.targetSent, 10)
        XCTAssertEqual(summary.worstJitterMilliseconds ?? -1, 4, accuracy: 0.001)
    }

    func testTargetLossDegradesTheVerdict() {
        let summary = MTRSummary(
            report: report([
                hop(1, "10.0.0.1", sent: 10, received: 10),
                hop(2, "203.0.113.9", sent: 10, received: 8),
            ]))

        XCTAssertEqual(summary.verdict, .degraded)
        XCTAssertEqual(summary.targetLossPercent ?? -1, 20, accuracy: 0.001)
        XCTAssertFalse(summary.hasIntermediateLoss)
    }

    func testHopWithoutMeasurementsHasUnknownLossNotZero() {
        let unknown = hop(2, nil, sent: 0, received: 0)
        XCTAssertNil(unknown.lossPercentIfMeasured)
        XCTAssertFalse(unknown.hasMeasurements)
        XCTAssertEqual(MTRText.lossPercent(unknown.lossPercentIfMeasured), "—")
        XCTAssertEqual(MTRText.replies(received: 0, sent: 0), "—")

        let summary = MTRSummary(report: report([hop(1, "10.0.0.1", sent: 0, received: 0)]))
        XCTAssertEqual(summary.verdict, .unknown)
        XCTAssertNil(summary.targetLossPercent)
    }

    func testTargetThatNeverAnsweredIsUnknownNotFailed() {
        let summary = MTRSummary(
            report: report([
                hop(1, "10.0.0.1", sent: 10, received: 10),
                hop(2, nil, sent: 10, received: 0, average: nil),
            ]))

        XCTAssertEqual(summary.verdict, .unknown)
        XCTAssertEqual(summary.targetLossPercent ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(summary.targetReceived, 0)
        XCTAssertEqual(summary.targetSent, 10)
    }

    func testEmptyReportIsUnknown() {
        let summary = MTRSummary(report: report([], rounds: 0))
        XCTAssertEqual(summary.verdict, .unknown)
        XCTAssertEqual(summary.hopCount, 0)
        XCTAssertNil(summary.targetHop)
        XCTAssertNil(summary.worstIntermediateLossPercent)
        XCTAssertNil(summary.worstJitterMilliseconds)
    }

    func testCopyTextIncludesUnitsAndMeasurementCounts() {
        let text = report(
            [
                hop(1, "10.0.0.1", sent: 10, received: 10, average: 2.5, jitter: 0.4),
                hop(2, "203.0.113.9", sent: 10, received: 8, average: 12, jitter: 1.2),
                hop(3, nil, sent: 0, received: 0, average: nil),
            ], rounds: 10
        ).copyText
        let lines = text.components(separatedBy: "\n")

        XCTAssertEqual(lines.first, "LanFi MTR target.example · 10 rounds")
        XCTAssertTrue(lines[2].contains("\tloss 0%\treceived 10/10"))
        XCTAssertTrue(lines[2].contains("\tavg 2.5 ms\t"))
        XCTAssertTrue(lines[3].contains("\tloss 20%\treceived 8/10"))
        XCTAssertTrue(lines[4].contains("\tloss —\treceived 0/0"))
        XCTAssertTrue(lines[4].contains("avg —"))
    }
}
