import XCTest

final class SurveyAPClusteringTests: XCTestCase {
    private func ap(_ x: Double, _ y: Double, name: String? = nil) -> SurveyAccessPoint {
        SurveyAccessPoint.new(x: x, y: y, name: name)
    }

    func testNearbyAPsCollapseIntoOneCluster() {
        let clusters = SurveyAPClusterer.clusters(
            [ap(0.40, 0.40), ap(0.42, 0.41), ap(0.80, 0.80)],
            separationMeters: 3, planWidthMeters: 10, planHeightMeters: 10)
        XCTAssertEqual(clusters.count, 2)
        XCTAssertEqual(clusters.first?.count, 2)
        XCTAssertEqual(clusters.first?.x ?? 0, 0.41, accuracy: 0.001)
        XCTAssertEqual(clusters.first?.y ?? 0, 0.405, accuracy: 0.001)
    }

    func testDistantAPsStaySeparate() {
        let clusters = SurveyAPClusterer.clusters(
            [ap(0.1, 0.1), ap(0.9, 0.9)],
            separationMeters: 3, planWidthMeters: 10, planHeightMeters: 10)
        XCTAssertEqual(clusters.count, 2)
        XCTAssertEqual(clusters.map(\.count), [1, 1])
    }

    func testASingleAPIsItsOwnCluster() {
        let clusters = SurveyAPClusterer.clusters(
            [ap(0.5, 0.5)], separationMeters: 30, planWidthMeters: 10, planHeightMeters: 10)
        XCTAssertEqual(clusters.count, 1)
        XCTAssertEqual(clusters.first?.count, 1)
        XCTAssertEqual(clusters.first?.x, 0.5)
    }

    func testEmptyPlanHasNoClusters() {
        XCTAssertTrue(
            SurveyAPClusterer.clusters(
                [], separationMeters: 3, planWidthMeters: 10, planHeightMeters: 10
            ).isEmpty)
    }

    func testPlacedNameWinsAndUnnamedAPFallsBackToItsNumber() {
        XCTAssertEqual(ap(0.2, 0.2, name: "Lobby").displayName(index: 0), "Lobby")
        XCTAssertEqual(ap(0.2, 0.2, name: "  ").displayName(index: 2), "AP 3")
        XCTAssertEqual(ap(0.2, 0.2).displayName(index: 1), "AP 2")
    }
}
