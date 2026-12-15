import XCTest
@testable import LanFiCore

/// The one duration recipe the monitor, the reliability card and both report
/// writers share, so one window cannot print two ways.
final class TimeFormattingTests: XCTestCase {
    func testDurationPicksTheLargestWholeUnit() {
        XCTAssertEqual(TimeFormat.duration(0), "0 s")
        XCTAssertEqual(TimeFormat.duration(42), "42 s")
        XCTAssertEqual(TimeFormat.duration(59.6), "1 min")
        XCTAssertEqual(TimeFormat.duration(60), "1 min")
        XCTAssertEqual(TimeFormat.duration(3_599), "59 min")
        XCTAssertEqual(TimeFormat.duration(3_600), "1 h 0 min")
        XCTAssertEqual(TimeFormat.duration(3_900), "1 h 5 min")
    }

    /// A negative span is a clock glitch, not a negative time.
    func testNegativeDurationReadsAsZero() {
        XCTAssertEqual(TimeFormat.duration(-30), "0 s")
    }
}
