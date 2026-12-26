import XCTest

@testable import LanFi

final class ToolkitProgressTests: XCTestCase {
    func testFractionNeedsAKnownPositiveTotal() {
        XCTAssertNil(ToolkitProgress.fraction(completed: 0, total: 0))
        XCTAssertNil(ToolkitProgress.fraction(completed: 3, total: -1))
    }

    func testFractionReportsCompletedShare() {
        XCTAssertEqual(ToolkitProgress.fraction(completed: 0, total: 10), 0)
        XCTAssertEqual(ToolkitProgress.fraction(completed: 4, total: 10), 0.4)
        XCTAssertEqual(ToolkitProgress.fraction(completed: 10, total: 10), 1)
    }

    func testFractionClampsOvershoot() {
        XCTAssertEqual(ToolkitProgress.fraction(completed: 15, total: 10), 1)
    }

    func testClampRejectsNonFiniteAndOutOfRangeValues() {
        XCTAssertEqual(ToolkitProgress.clamp(-0.5), 0)
        XCTAssertEqual(ToolkitProgress.clamp(1.5), 1)
        XCTAssertEqual(ToolkitProgress.clamp(.nan), 0)
        XCTAssertEqual(ToolkitProgress.clamp(.infinity), 0)
    }
}
