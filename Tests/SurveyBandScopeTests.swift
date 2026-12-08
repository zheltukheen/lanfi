import XCTest

final class SurveyBandScopeTests: XCTestCase {
    private func sample(band: WiFiBand?) -> SurveySample {
        SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -60, ssid: "S", bssid: "B",
            recordedAt: Date(), band: band)
    }

    func testAllKeepsEverySampleIncludingUnlabelled() {
        let samples = [sample(band: .band24), sample(band: .band5), sample(band: nil)]
        XCTAssertEqual(SurveyBandScope.all.filter(samples).count, 3)
        XCTAssertTrue(SurveyBandScope.all.includes(nil))
    }

    func testOneBandKeepsOnlyThatBand() {
        let samples = [sample(band: .band24), sample(band: .band5), sample(band: nil)]
        XCTAssertEqual(SurveyBandScope.band5.filter(samples).count, 1)
        XCTAssertEqual(SurveyBandScope.band5.filter(samples).first?.band, .band5)
        XCTAssertFalse(SurveyBandScope.band5.includes(nil))
    }

    func testEveryScopeHasATitle() {
        for scope in SurveyBandScope.allCases {
            XCTAssertFalse(scope.title.isEmpty, "\(scope)")
        }
    }
}
