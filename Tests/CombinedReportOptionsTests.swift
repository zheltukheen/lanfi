import XCTest
import LanFiCore

final class CombinedReportOptionsTests: XCTestCase {
    private func sample(rssi: Int, band: WiFiBand?) -> SurveySample {
        SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: rssi, ssid: "S", bssid: "B",
            recordedAt: Date(), band: band)
    }

    private func report() -> CombinedReport {
        var project = SurveyProject.new(name: "HQ")
        project.samples = [sample(rssi: -50, band: .band24), sample(rssi: -70, band: .band5)]
        return CombinedReportBuilder.make(
            networks: [],
            analysis: .empty,
            survey: project,
            diagnostics: nil,
            speedTests: [],
            events: [
                MonitorEvent(
                    at: Date(), kind: .connected, bssid: "AA:BB", ssid: "S",
                    detail: "joined")
            ])
    }

    func testBandRowsComeFromTheSurvey() {
        let bands = report().bands
        XCTAssertEqual(bands.count, 2)
        XCTAssertEqual(bands[0].band, "2.4 GHz")
        XCTAssertEqual(bands[0].sampleCount, 1)
        XCTAssertEqual(bands[0].averageRSSI, -50)
        XCTAssertEqual(bands[1].band, "5 GHz")
    }

    func testHTMLSectionsFollowTheOptions() {
        let full = CombinedReportExporter.html(for: report())
        XCTAssertTrue(full.contains("Survey bands"))
        XCTAssertTrue(full.contains("Monitor events"))

        var options = CombinedReportOptions.all
        options.bands = false
        options.events = false
        let reduced = CombinedReportExporter.html(for: report(), options: options)
        XCTAssertFalse(reduced.contains("Survey bands"))
        XCTAssertFalse(reduced.contains("Monitor events"))
        XCTAssertTrue(reduced.contains("Scan"))
        XCTAssertTrue(reduced.contains("diagnostic checks"))
    }

    func testMarkdownSectionsFollowTheOptions() {
        var options = CombinedReportOptions.all
        options.events = false
        options.bands = false
        let markdown = CombinedReportMarkdownExporter.markdown(
            for: report(), options: options)
        XCTAssertFalse(markdown.contains("## Monitor events"))
        XCTAssertFalse(markdown.contains("## Survey bands"))
        XCTAssertTrue(markdown.contains("## Scan"))
    }

    func testOptionsRoundTripThroughTheStoredJSON() {
        var options = CombinedReportOptions.all
        options.scan = false
        options.anonymize = true
        XCTAssertEqual(CombinedReportOptions(json: options.json), options)
        XCTAssertEqual(CombinedReportOptions(json: "not json"), .all)
    }

    func testSummaryTilesFollowTheOptions() {
        var options = CombinedReportOptions.all
        options.diagnostics = false
        options.findings = false
        let html = CombinedReportExporter.html(for: report(), options: options)
        XCTAssertFalse(html.contains("diagnostic checks"))
        XCTAssertFalse(html.contains("security findings"))
        XCTAssertTrue(html.contains("networks in scan"))
    }

    func testFormatMetadata() {
        XCTAssertEqual(CombinedReportExport.Format.allCases.count, 3)
        XCTAssertEqual(CombinedReportExport.Format.markdown.fileExtension, "md")
        XCTAssertEqual(CombinedReportExport.Format.pdf.fileExtension, "pdf")
    }
}
