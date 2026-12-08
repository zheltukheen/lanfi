import XCTest

final class SurveyPlanMetersTests: XCTestCase {
    func testStoredWidthAndHeightWin() {
        var project = SurveyProject.new()
        project.planWidthMeters = 20
        project.planHeightMeters = 8
        let meters = project.planMeters(imageAspectRatio: 0.5)
        XCTAssertEqual(meters.width, 20)
        XCTAssertEqual(meters.height, 8)
    }

    func testImageAspectFillsTheMissingHeight() {
        var project = SurveyProject.new()
        project.planWidthMeters = 20
        let meters = project.planMeters(imageAspectRatio: 0.5)
        XCTAssertEqual(meters.width, 20)
        XCTAssertEqual(meters.height, 10)
    }

    func testDefaultFootprint() {
        let project = SurveyProject.new()
        let meters = project.planMeters()
        XCTAssertEqual(meters.width, 12)
        XCTAssertEqual(meters.height, 8.4, accuracy: 0.0001)
    }

    func testFallbackWidthIsAParameter() {
        XCTAssertEqual(SurveyProject.new().planMeters(fallbackWidth: 30).width, 30)
    }
}
