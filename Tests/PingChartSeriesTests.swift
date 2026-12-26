import XCTest
import LanFiCore

@testable import LanFi

final class PingChartSeriesTests: XCTestCase {
    private func sample(_ sequence: Int, _ rtt: Double?) -> PingSample {
        PingSample(sequence: sequence, rttMilliseconds: rtt)
    }

    func testRepliesInOneSegmentWithoutGaps() {
        let points = PingChartSeries.points(from: [
            sample(1, 10), sample(2, 12), sample(3, 11),
        ])
        XCTAssertEqual(points.map(\.segment), [0, 0, 0])
        XCTAssertEqual(points.map(\.sequence), [1, 2, 3])
    }

    func testTimeoutStartsANewSegmentAndAddsNoZeroPoint() {
        let points = PingChartSeries.points(from: [
            sample(1, 10), sample(2, nil), sample(3, 14),
        ])
        XCTAssertEqual(points.map(\.sequence), [1, 3])
        XCTAssertEqual(points.map(\.segment), [0, 1])
        XCTAssertFalse(points.contains { $0.rttMilliseconds == 0 })
    }

    func testMissingSequenceAlsoBreaksTheLine() {
        let points = PingChartSeries.points(from: [
            sample(1, 10), sample(3, 14), sample(4, 15),
        ])
        XCTAssertEqual(points.map(\.segment), [0, 1, 1])
    }

    func testAllTimeoutsProduceNoPoints() {
        XCTAssertTrue(
            PingChartSeries.points(from: [sample(1, nil), sample(2, nil)]).isEmpty)
        XCTAssertTrue(PingChartSeries.points(from: PingStatistics(host: "h", samples: [])).isEmpty)
    }

    func testOneReplyIsOnePoint() {
        let points = PingChartSeries.points(from: [sample(1, 7.5)])
        XCTAssertEqual(points, [PingChartPoint(sequence: 1, rttMilliseconds: 7.5, segment: 0)])
    }
}
