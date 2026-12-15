import XCTest
@testable import LanFiCore

final class SurveyPlanViewportTests: XCTestCase {
    private let sheet = CGRect(x: 0, y: 0, width: 200, height: 100)

    func testZoomIsAroundTheCentre() {
        let viewport = SurveyPlanViewport(sheet: sheet, zoom: 2)
        XCTAssertEqual(
            viewport.zoomedSheet, CGRect(x: -100, y: -50, width: 400, height: 200))
    }

    func testNormalizedRoundTripsTheDrawnCorners() {
        let viewport = SurveyPlanViewport(
            sheet: sheet, zoom: 2, pan: CGSize(width: -30, height: 10))
        let rect = viewport.zoomedSheet
        XCTAssertEqual(
            viewport.normalized(CGPoint(x: rect.minX, y: rect.minY)),
            CGPoint(x: 0, y: 0))
        XCTAssertEqual(
            viewport.normalized(CGPoint(x: rect.maxX, y: rect.maxY)),
            CGPoint(x: 1, y: 1))
        XCTAssertNil(viewport.normalized(CGPoint(x: rect.minX - 1, y: rect.midY)))
    }

    func testPanIsClampedToThePlanEdges() {
        let viewport = SurveyPlanViewport(sheet: sheet, zoom: 2)
        XCTAssertEqual(
            viewport.clampedPan(
                CGSize(width: 500, height: -500), in: CGSize(width: 200, height: 100)),
            CGSize(width: 100, height: -50))
        let atOne = SurveyPlanViewport(sheet: sheet, zoom: 1)
            .clampedPan(CGSize(width: 50, height: 50), in: CGSize(width: 200, height: 100))
        XCTAssertEqual(atOne, .zero)
    }

    func testZoomBelowOneResetsPan() {
        var viewport = SurveyPlanViewport(
            sheet: sheet, zoom: 1.2, pan: CGSize(width: 10, height: 10))
        viewport = viewport.zoomed(by: 0.5)
        XCTAssertEqual(viewport.pan, .zero)
        XCTAssertEqual(viewport.zoom, 0.6)
    }
}
