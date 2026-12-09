import PDFKit
import XCTest

final class SurveyAPReportTests: XCTestCase {
    private func project(accessPoints: [SurveyAccessPoint]) -> SurveyProject {
        var project = SurveyProject.new(name: "HQ")
        project.planWidthMeters = 20
        project.planHeightMeters = 20
        project.accessPoints = accessPoints
        return project
    }

    func testTwoEvenAPsSplitThePlanBetweenThem() {
        let project = project(accessPoints: [
            SurveyAccessPoint.new(x: 0.25, y: 0.5, name: "Left"),
            SurveyAccessPoint.new(x: 0.75, y: 0.5, name: "Right"),
        ])
        let summaries = SurveyAPReport.summaries(project: project)
        XCTAssertEqual(summaries.count, 2)
        XCTAssertEqual(summaries.map(\.name).sorted(), ["Left", "Right"])
        let total = summaries.map(\.servedCells).reduce(0, +)
        XCTAssertGreaterThan(total, 0)
        for summary in summaries {
            XCTAssertGreaterThan(summary.servedCells, 0)
            XCTAssertEqual(summary.totalCells, SurveyAPReport.gridSide * SurveyAPReport.gridSide)
            XCTAssertNotNil(summary.averageRSSI)
        }
        // Both radios hear the whole floor, and the split should be close.
        let shares = summaries.map(\.coverageShare)
        XCTAssertEqual(shares.reduce(0, +), 1, accuracy: 0.06)
    }

    func testAWeakAPKeepsARowWithZeroCoverage() {
        let project = project(accessPoints: [
            SurveyAccessPoint.new(x: 0.5, y: 0.5, txPowerDbm: 20, name: "Strong"),
            SurveyAccessPoint.new(x: 0.9, y: 0.9, txPowerDbm: -40, name: "Weak"),
        ])
        let summaries = SurveyAPReport.summaries(project: project)
        let weak = summaries.first { $0.name == "Weak" }
        XCTAssertNotNil(weak, "a placed AP that covers nothing must still be listed")
        XCTAssertEqual(weak?.servedCells, 0)
        XCTAssertNil(weak?.averageRSSI)
        XCTAssertEqual(weak?.averageText, "—")
        XCTAssertEqual(summaries.first?.name, "Strong")
    }

    func testCutoutsAreNotCounted() throws {
        var project = SurveyProject.new(name: "HQ")
        project.planWidthMeters = 20
        project.planHeightMeters = 20
        project.accessPoints = [SurveyAccessPoint.new(x: 0.5, y: 0.5)]
        project.cutouts = [
            SurveyCutout.new(points: [
                SurveyPoint(x: 0, y: 0), SurveyPoint(x: 0.5, y: 0),
                SurveyPoint(x: 0.5, y: 1), SurveyPoint(x: 0, y: 1),
            ])
        ]
        let summaries = SurveyAPReport.summaries(project: project)
        let total = try XCTUnwrap(summaries.first?.totalCells)
        XCTAssertEqual(
            Double(total), Double(SurveyAPReport.gridSide * SurveyAPReport.gridSide) / 2,
            accuracy: 80)
    }

    func testUnnamedAPsGetStableNumbers() {
        let project = project(accessPoints: [
            SurveyAccessPoint.new(x: 0.2, y: 0.2),
            SurveyAccessPoint.new(x: 0.8, y: 0.8),
        ])
        let names = SurveyAPReport.summaries(project: project).map(\.name).sorted()
        XCTAssertEqual(names, ["AP 1", "AP 2"])
    }

    func testReportPDFHasThePlanAndTheAppendix() throws {
        let project = project(accessPoints: [
            SurveyAccessPoint.new(x: 0.3, y: 0.5, name: "Lobby")
        ])
        let data = SurveyReportExporter.makeAPReportPDF(
            project: project, image: nil, networkName: "Test Wi-Fi")
        let document = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(document.pageCount, 2)
        let text = try XCTUnwrap(document.page(at: 1)?.string)
        XCTAssertTrue(text.contains("AP by AP"))
        XCTAssertTrue(text.contains("Lobby"))
    }
}
