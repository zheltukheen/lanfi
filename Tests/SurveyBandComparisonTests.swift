import XCTest

final class SurveyBandComparisonTests: XCTestCase {
    private func sample(rssi: Int, band: WiFiBand?) -> SurveySample {
        SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: rssi, ssid: "S", bssid: "B",
            recordedAt: Date(), band: band)
    }

    func testSummariesSplitByBandAndIgnoreUnlabelledPoints() {
        let samples = [
            sample(rssi: -50, band: .band24), sample(rssi: -70, band: .band24),
            sample(rssi: -65, band: .band5), sample(rssi: -80, band: nil),
        ]
        let summaries = SurveyBandComparison.summaries(samples: samples)
        XCTAssertEqual(summaries.map(\.scope), [.band24, .band5, .band6])
        XCTAssertEqual(summaries[0].sampleCount, 2)
        XCTAssertEqual(summaries[0].averageRSSI, -60)
        XCTAssertEqual(summaries[0].weakestRSSI, -70)
        XCTAssertEqual(summaries[0].strongestRSSI, -50)
        XCTAssertEqual(summaries[1].sampleCount, 1)
        XCTAssertFalse(summaries[2].hasData)
    }

    func testLayerDistinguishesMissingNoiseFromZero() {
        var zero = sample(rssi: -55, band: .band24)
        zero.noiseDbm = 0
        let missing = sample(rssi: -65, band: .band5)
        let summaries = SurveyBandComparison.summaries(samples: [zero, missing], layer: .noise)
        XCTAssertEqual(summaries[0].averageRSSI, 0)
        XCTAssertNil(summaries[1].averageRSSI)
        XCTAssertEqual(summaries[1].detail, String(localized: "No measurement"))
        XCTAssertTrue(summaries[1].accessibilityPoints.isEmpty)
        XCTAssertEqual(summaries[2].detail, String(localized: "No points"))
    }

    func testEmptyBandSaysNoPoints() {
        let summaries = SurveyBandComparison.summaries(samples: [])
        XCTAssertEqual(summaries.count, 3)
        for summary in summaries {
            XCTAssertFalse(summary.hasData)
            XCTAssertNil(summary.averageRSSI)
            XCTAssertEqual(summary.detail, String(localized: "No points"))
        }
    }

    func testDetailCarriesTheAverageAndRange() {
        let summary = SurveyBandComparison.summaries(
            samples: [sample(rssi: -40, band: .band6), sample(rssi: -80, band: .band6)]
        )[2]
        XCTAssertTrue(summary.detail.contains("-60"))
        XCTAssertTrue(summary.detail.contains("-80"))
    }

    func testAccessibilityPointsCarryWeakestAverageStrongest() {
        let summary = SurveyBandSummary(
            scope: .band5, sampleCount: 3, averageRSSI: -60,
            weakestRSSI: -80, strongestRSSI: -40)
        let points = summary.accessibilityPoints
        XCTAssertEqual(points.map(\.region), [0, 1, 2])
        XCTAssertEqual(points.map(\.dbm), [-80, -60, -40])
    }

    func testAccessibilityPointsAreEmptyWithoutData() {
        let summary = SurveyBandSummary(
            scope: .band6, sampleCount: 0, averageRSSI: nil,
            weakestRSSI: nil, strongestRSSI: nil)
        XCTAssertTrue(summary.accessibilityPoints.isEmpty)
    }
}
