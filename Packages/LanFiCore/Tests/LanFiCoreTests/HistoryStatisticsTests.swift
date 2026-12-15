import XCTest
@testable import LanFiCore

final class HistoryStatisticsTests: XCTestCase {

    func testAccessibilityPointsKeepSmallHistoriesUnchanged() {
        XCTAssertEqual([Int]([-70, -65, -60]).accessibilityPoints(), [-70, -65, -60])
    }

    func testAccessibilityPointsAreEmptyWithoutValues() {
        let values: [Int] = []
        XCTAssertTrue(values.accessibilityPoints().isEmpty)
    }

    func testAccessibilityPointsDownsampleLongHistoriesEvenly() {
        let values = (0..<1000).map { -90 + $0 % 40 }
        let points = values.accessibilityPoints(limit: 200)
        XCTAssertEqual(points.count, 200)
        XCTAssertEqual(points.first, values.first)
        XCTAssertEqual(points.last, values.last)
    }

    func testInspectorSeriesSkipsMissingValues() {
        let series = InspectorSeries(name: "Noise", values: [nil, -95, -93, nil, -90], unit: "dBm")
        XCTAssertEqual(series.accessibilityValues, [-95, -93, -90])
    }
}
