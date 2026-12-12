import XCTest

final class SurveyCSVImportTests: XCTestCase {
    private func sample(
        x: Double = 0.25, y: Double = 0.75, rssi: Int = -60, ssid: String = "Office",
        noise: Int? = -90, download: Double? = 120.5, upload: Double? = 40.25,
        latency: Double? = 18.5, responsiveness: Double? = 700,
        jitter: Double? = 8.5, txRate: Double? = 866, neighbors: Int? = 3,
        secondary: Int? = -72, loss: Double? = 12.5,
        generation: WiFiStandard? = .mode11ax, band: WiFiBand? = .band5
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: ssid, bssid: "AA:BB",
            recordedAt: Date(timeIntervalSince1970: 0), downloadMbps: download,
            latencyMilliseconds: latency, band: band, noiseDbm: noise,
            generation: generation, uploadMbps: upload, responsiveness: responsiveness,
            jitterMilliseconds: jitter, txRateMbps: txRate, neighborCount: neighbors,
            secondarySignalDbm: secondary, lossPercent: loss)
    }

    func testSpreadsheetStyleIntegerIsAccepted() throws {
        XCTAssertEqual(SurveyCSVImport.posixInt("-74.0"), -74)
        XCTAssertEqual(SurveyCSVImport.posixInt("55,0"), 55)
        XCTAssertNil(SurveyCSVImport.posixInt("-74.5"))
        XCTAssertEqual(SurveyCSVImport.posixInt("6"), 6)
    }

    func testDerivedColumnsDoNotOverrideMeasuredValues() throws {
        // The verdict and SNR columns are output only: an old or edited file
        // must not decide the result for a strong point.
        let header = "x,y,rssi,noiseDbm,snr,failedRequirement"
        let row = "0.5,0.5,-45,-90,-20,Signal is too weak"
        let point = try XCTUnwrap(
            SurveyCSVImport.parse(header + "\n" + row + "\n").first)
        XCTAssertEqual(point.rssi, -45)
        XCTAssertEqual(point.noiseDbm, -90)
    }

    func testExportedCSVRoundTrips() throws {
        let original = sample()
        let imported = try SurveyCSVImport.parse(SurveyCSVExport.csv(samples: [original]))
        XCTAssertEqual(imported.count, 1)
        let point = try XCTUnwrap(imported.first)
        XCTAssertEqual(point.x, original.x)
        XCTAssertEqual(point.y, original.y)
        XCTAssertEqual(point.rssi, original.rssi)
        XCTAssertEqual(point.ssid, original.ssid)
        XCTAssertEqual(point.bssid, original.bssid)
        XCTAssertEqual(point.band, original.band)
        XCTAssertEqual(point.noiseDbm, original.noiseDbm)
        XCTAssertEqual(point.downloadMbps, original.downloadMbps)
        XCTAssertEqual(point.uploadMbps, original.uploadMbps)
        XCTAssertEqual(point.latencyMilliseconds, original.latencyMilliseconds)
        XCTAssertEqual(point.responsiveness, original.responsiveness)
        XCTAssertEqual(point.jitterMilliseconds, original.jitterMilliseconds)
        XCTAssertEqual(point.txRateMbps, original.txRateMbps)
        XCTAssertEqual(point.neighborCount, original.neighborCount)
        XCTAssertEqual(point.secondarySignalDbm, original.secondarySignalDbm)
        XCTAssertEqual(point.lossPercent, original.lossPercent)
        XCTAssertEqual(point.generation, original.generation)
        XCTAssertEqual(point.recordedAt, original.recordedAt)
    }

    func testQuotedFieldsSurviveARoundTrip() throws {
        let original = sample(ssid: "Cafe, \"Guest\"\n2")
        let imported = try SurveyCSVImport.parse(SurveyCSVExport.csv(samples: [original]))
        XCTAssertEqual(imported.first?.ssid, original.ssid)
    }

    func testMissingRequiredHeaderIsReported() {
        XCTAssertThrowsError(try SurveyCSVImport.parse("x,y\n0.1,0.2")) { error in
            XCTAssertEqual(error as? SurveyCSVImportError, .missingHeader("rssi"))
        }
    }

    func testBadRowReportsItsLine() {
        let csv = "x,y,rssi\n0.1,0.2,-50\nnot-a-number,0.2,-50\n"
        XCTAssertThrowsError(try SurveyCSVImport.parse(csv)) { error in
            guard case .row(let line, _) = error as? SurveyCSVImportError else {
                return XCTFail("expected a row error, got \(error)")
            }
            XCTAssertEqual(line, 3)
        }
    }

    func testCoordinatesMustBeFractions() {
        XCTAssertThrowsError(try SurveyCSVImport.parse("x,y,rssi\n2,0.2,-50")) { error in
            guard case .row = error as? SurveyCSVImportError else {
                return XCTFail("expected a row error, got \(error)")
            }
        }
    }

    func testUnknownColumnsAreIgnoredAndBlankLinesSkipped() throws {
        let csv = "note,x,y,rssi\r\nhello,0.1,0.2,-50\r\n\r\n,0.3,0.4,-60\r\n"
        let imported = try SurveyCSVImport.parse(csv)
        XCTAssertEqual(imported.count, 2)
        XCTAssertEqual(imported[0].x, 0.1)
        XCTAssertEqual(imported[1].rssi, -60)
    }

    func testEmptyInputIsRejected() {
        XCTAssertThrowsError(try SurveyCSVImport.parse("")) { error in
            XCTAssertEqual(error as? SurveyCSVImportError, .empty)
        }
    }

    func testRowParserHandlesQuotesAndEmbeddedNewlines() {
        let rows = SurveyCSVImport.parseRows("a,\"b,c\",\"d\"\"e\"\n\"f\ng\",h\n")
        XCTAssertEqual(rows, [["a", "b,c", "d\"e"], ["f\ng", "h"]])
    }

    func testOptionalColumnsReadTheirOwnTypes() throws {
        let csv = """
            x,y,rssi,band,generation,noiseDbm,downloadMbps
            0.5,0.5,-70,6GHz,11be,-95,510.5
            """
        let point = try XCTUnwrap(try SurveyCSVImport.parse(csv).first)
        XCTAssertEqual(point.band, .band6)
        XCTAssertEqual(point.generation, .mode11be)
        XCTAssertEqual(point.noiseDbm, -95)
        XCTAssertEqual(point.downloadMbps, 510.5)
    }
}
