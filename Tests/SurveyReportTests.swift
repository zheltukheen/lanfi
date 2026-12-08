import PDFKit
import XCTest

final class SurveyReportTests: XCTestCase {
    func testPDFReportContainsPlan() {
        let project = SurveyProject.new(name: "HQ")
        let data = SurveyReportExporter.makePDF(
            project: project, image: nil, networkName: "Test Wi-Fi"
        )
        XCTAssertGreaterThan(data.count, 500)
        XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "%PDF")
    }

    func testBandReportHasOnePagePerBandWithPoints() throws {
        var project = SurveyProject.new(name: "HQ")
        project.planWidthMeters = 20
        project.planHeightMeters = 10
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.2, y: 0.5, rssi: -50, ssid: "S", bssid: "B",
                recordedAt: Date(), band: .band24),
            SurveySample(
                id: UUID(), x: 0.8, y: 0.5, rssi: -70, ssid: "S", bssid: "B",
                recordedAt: Date(), band: .band5),
        ]
        let data = SurveyReportExporter.makeBandReportPDF(
            project: project, image: nil, networkName: "Test")
        let document = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(document.pageCount, 2)
    }
}
