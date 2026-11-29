import XCTest

/// G9: the heatmap paints signal, noise, SNR, AP count and interference; the
/// measured ones come from the walk, the derived ones from the placed APs.
final class SurveyHeatLayerTests: XCTestCase {
    private func sample(
        id: String = UUID().uuidString, x: Double, y: Double, rssi: Int, noise: Int? = nil
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(timeIntervalSince1970: 1), noiseDbm: noise)
    }

    func testMeasuredValuesComeFromThePoint() {
        let point = sample(x: 0.5, y: 0.5, rssi: -62, noise: -92)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .signal), -62)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .noise), -92)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .snr), 30)
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .apCount))
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .interference))
    }

    func testPointWithoutANoiseFloorHasNoSnr() {
        let point = sample(x: 0.5, y: 0.5, rssi: -62)
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .noise))
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .snr))
    }

    func testNoiseIsInterpolatedWithoutWallLoss() {
        let wall = SurveyWall(id: UUID(), x1: 0.5, y1: 0, x2: 0.5, y2: 1, attenuationDb: 20)
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -50, noise: -95),
            sample(x: 0.8, y: 0.5, rssi: -50, noise: -95),
        ]
        let signal = SurveyInterpolator.estimate(
            x: 0.2, y: 0.5, samples: samples, walls: [wall])
        let noise = SurveyInterpolator.estimate(
            x: 0.2, y: 0.5, samples: samples, walls: [wall],
            value: { SurveyHeatLayer.measuredValue($0, layer: .noise) ?? -100 },
            appliesWallLoss: false)
        XCTAssertEqual(noise, -95, "A noise floor does not drop through a wall")
        XCTAssertEqual(signal, -50)
    }

    func testInterferenceIsServingPowerOverTheRest() {
        func prediction(_ rssi: Int) -> SurveyPredictor.Prediction {
            SurveyPredictor.Prediction(
                accessPoint: SurveyAccessPoint.new(x: 0.5, y: 0.5), rssi: rssi)
        }
        XCTAssertNil(SurveyHeatMetrics.interferenceDb([]))
        XCTAssertEqual(SurveyHeatMetrics.interferenceDb([prediction(-50)]), 40)
        XCTAssertEqual(
            SurveyHeatMetrics.interferenceDb([prediction(-50), prediction(-50)]), 0)
        XCTAssertEqual(
            SurveyHeatMetrics.interferenceDb([prediction(-50), prediction(-60)]), 10)
    }

    func testAccessPointCountAppliesTheThreshold() {
        func prediction(_ rssi: Int) -> SurveyPredictor.Prediction {
            SurveyPredictor.Prediction(
                accessPoint: SurveyAccessPoint.new(x: 0.5, y: 0.5), rssi: rssi)
        }
        let predictions = [prediction(-55), prediction(-75), prediction(-69)]
        XCTAssertEqual(SurveyHeatMetrics.accessPointCount(predictions), 2)
        XCTAssertEqual(SurveyHeatMetrics.accessPointCount(predictions, thresholdDbm: -80), 3)
    }

    // MARK: - Grid

    private func request(
        layer: SurveyHeatLayer, samples: [SurveySample] = [],
        accessPoints: [SurveyAccessPoint] = [], predictive: Bool = false
    ) -> SurveyHeatmapRequest {
        SurveyHeatmapRequest(
            columns: 10, rows: 6, cellSize: 10, pixelWidth: 100, pixelHeight: 60,
            samples: samples, walls: [], obstacles: [], accessPoints: accessPoints,
            predictiveMode: predictive, planWidthMeters: 20, planHeightMeters: 12,
            layer: layer)
    }

    private func center(_ grid: HeatGridCache.Grid) -> Int? {
        let column = grid.columns / 2
        let row = grid.rows / 2
        return grid.cells[row * grid.columns + column]
    }

    func testAPCountLayerCountsCoveringRadios() {
        let grid = request(
            layer: .apCount,
            accessPoints: [
                SurveyAccessPoint.new(x: 0.3, y: 0.5, txPowerDbm: 20),
                SurveyAccessPoint.new(x: 0.7, y: 0.5, txPowerDbm: 20),
            ],
            predictive: true
        ).build()
        XCTAssertEqual(center(grid), 2, "Both radios reach the middle of a 20 m floor")
    }

    func testInterferenceLayerNeedsAtLeastOneAP() {
        XCTAssertNil(center(request(layer: .interference, predictive: true).build()))
        let grid = request(
            layer: .interference,
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)],
            predictive: true
        ).build()
        XCTAssertEqual(center(grid), 40)
    }

    func testMeasuredLayersAreEmptyInPredictiveMode() {
        let samples = [sample(x: 0.5, y: 0.5, rssi: -60, noise: -95)]
        let noise = request(
            layer: .noise, samples: samples,
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)], predictive: true
        ).build()
        XCTAssertTrue(noise.cells.allSatisfy { $0 == nil })
    }

    func testNoiseLayerInterpolatesTheWalk() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -60, noise: -95),
            sample(x: 0.8, y: 0.5, rssi: -60, noise: -95),
        ]
        let grid = request(layer: .noise, samples: samples).build()
        XCTAssertEqual(center(grid), -95)
    }

    func testSnrLayerSitsBetweenRssiAndNoise() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -60, noise: -90),
            sample(x: 0.8, y: 0.5, rssi: -60, noise: -90),
        ]
        let grid = request(layer: .snr, samples: samples).build()
        XCTAssertEqual(center(grid), 30)
    }
}

final class HeatPaletteScaleTests: XCTestCase {
    func testDbmClampIsOptOutForOtherUnits() {
        let snr = [28, 30, 32, 34, 36, 38]
        let clamped = HeatPalette.measured(snr)
        let unclamped = HeatPalette.measured(snr, clampToDbm: false)
        XCTAssertLessThanOrEqual(clamped.upper, -20, "A dBm window stays inside the ramp range")
        XCTAssertGreaterThan(unclamped.upper, 30, "An SNR window keeps its own values")
    }
}
