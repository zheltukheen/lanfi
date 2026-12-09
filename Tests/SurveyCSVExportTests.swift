import XCTest

final class SurveyCSVExportTests: XCTestCase {
    private func sample(
        rssi: Int = -60, ssid: String = "Office", noise: Int? = -90,
        download: Double? = 120.5, upload: Double? = 40.25,
        latency: Double? = 18.5, responsiveness: Double? = 700,
        generation: WiFiStandard? = .mode11ax, band: WiFiBand? = .band5
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: 0.25, y: 0.75, rssi: rssi, ssid: ssid, bssid: "AA:BB",
            recordedAt: Date(timeIntervalSince1970: 0), downloadMbps: download,
            latencyMilliseconds: latency, band: band, noiseDbm: noise,
            generation: generation, uploadMbps: upload, responsiveness: responsiveness)
    }

    func testHeaderIsAlwaysTheFullColumnList() {
        let csv = SurveyCSVExport.csv(samples: [])
        XCTAssertEqual(csv, SurveyCSVExport.columns.joined(separator: ",") + "\n")
    }

    func testRowCarriesEveryMeasuredField() throws {
        let csv = SurveyCSVExport.csv(samples: [sample()])
        let lines = csv.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        let cells = lines[1].split(separator: ",", omittingEmptySubsequences: false)
        XCTAssertEqual(String(cells[0]), "1970-01-01T00:00:00Z")
        XCTAssertEqual(String(cells[1]), "0.2500")
        XCTAssertEqual(String(cells[2]), "0.7500")
        XCTAssertEqual(String(cells[3]), "-60")
        XCTAssertEqual(String(cells[7]), "-90")
        XCTAssertEqual(String(cells[8]), "30")  // SNR
        XCTAssertEqual(String(cells[9]), "120.5000")
        XCTAssertEqual(String(cells[10]), "40.2500")
        XCTAssertEqual(String(cells[11]), "18.5000")
        XCTAssertEqual(String(cells[12]), "700.0000")
        XCTAssertEqual(String(cells[18]), "11ax")
    }

    func testFieldsWithCommasQuotesAndNewlinesAreEscaped() {
        let csv = SurveyCSVExport.csv(
            samples: [sample(ssid: "Cafe, \"Guest\"\n2")])
        XCTAssertTrue(csv.contains("\"Cafe, \"\"Guest\"\"\n2\""))
    }

    func testRequirementReasonsAreWrittenWhenEnabled() {
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        requirement.minRSSI = -50
        let csv = SurveyCSVExport.csv(samples: [sample(rssi: -70)], requirement: requirement)
        XCTAssertTrue(csv.contains("-70 < -50 dBm"))
        let off = SurveyCSVExport.csv(samples: [sample(rssi: -70)])
        XCTAssertFalse(off.contains("<"))
    }

    func testMissingOptionalValuesAreEmptyCells() throws {
        let csv = SurveyCSVExport.csv(
            samples: [
                sample(
                    noise: nil, download: nil, upload: nil, latency: nil,
                    responsiveness: nil, generation: nil, band: nil)
            ])
        let row = String(csv.split(separator: "\n")[1])
        let cells = row.split(separator: ",", omittingEmptySubsequences: false)
        XCTAssertEqual(cells.count, SurveyCSVExport.columns.count)
        XCTAssertEqual(cells[7], "")  // noiseDbm
        XCTAssertEqual(cells[9], "")  // downloadMbps
    }
}
