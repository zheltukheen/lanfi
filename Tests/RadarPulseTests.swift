import Foundation
import LanFiCore
import XCTest

final class RadarPulseTests: XCTestCase {
    func testNoReadingMeansNoPulse() {
        XCTAssertNil(RadarPulse.interval(forSmoothedRSSI: nil))
    }

    func testTheIntervalFallsAsTheSignalRises() {
        let strong = try! XCTUnwrap(RadarPulse.interval(forSmoothedRSSI: -50))
        let fair = try! XCTUnwrap(RadarPulse.interval(forSmoothedRSSI: -68))
        let weak = try! XCTUnwrap(RadarPulse.interval(forSmoothedRSSI: -85))
        XCTAssertLessThan(strong, fair)
        XCTAssertLessThan(fair, weak)
        XCTAssertGreaterThanOrEqual(strong, RadarPulse.fastestInterval)
        XCTAssertLessThanOrEqual(weak, RadarPulse.slowestInterval)
    }

    func testTheEndsOfTheRangeArePinned() {
        XCTAssertEqual(
            RadarPulse.interval(forSmoothedRSSI: RadarPulse.strongRSSI),
            RadarPulse.fastestInterval)
        XCTAssertEqual(
            RadarPulse.interval(forSmoothedRSSI: 0), RadarPulse.fastestInterval)
        XCTAssertEqual(
            RadarPulse.interval(forSmoothedRSSI: RadarPulse.weakRSSI),
            RadarPulse.slowestInterval)
        XCTAssertEqual(
            RadarPulse.interval(forSmoothedRSSI: -120), RadarPulse.slowestInterval)
    }

    func testTheIntervalIsMonotonicAcrossTheBand() {
        var previous = RadarPulse.interval(forSmoothedRSSI: -95)!
        for rssi in stride(from: -90.0, through: -45.0, by: 5) {
            let current = RadarPulse.interval(forSmoothedRSSI: rssi)!
            XCTAssertLessThanOrEqual(current, previous + 0.0001)
            previous = current
        }
    }

    func testAReadingIsStaleOnlyAfterTheCutoff() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(RadarPulse.isStale(lastSampleAt: nil, now: now))
        XCTAssertFalse(
            RadarPulse.isStale(lastSampleAt: now.addingTimeInterval(-2), now: now))
        XCTAssertFalse(
            RadarPulse.isStale(lastSampleAt: now.addingTimeInterval(-3), now: now))
        XCTAssertTrue(
            RadarPulse.isStale(lastSampleAt: now.addingTimeInterval(-3.5), now: now))
    }

    func testTheStaleCutoffFollowsTheLocatorRule() {
        XCTAssertEqual(SignalLocator().lostAfter, 3)
    }
}
