import XCTest

/// G9: the heatmap paints signal, noise, SNR, AP count and interference; the
/// measured ones come from the walk, the derived ones from the placed APs.
final class SurveyHeatLayerTests: XCTestCase {
    private func sample(
        id: String = UUID().uuidString, x: Double, y: Double, rssi: Int, noise: Int? = nil,
        band: WiFiBand? = nil, downloadMbps: Double? = nil
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(timeIntervalSince1970: 1), downloadMbps: downloadMbps,
            band: band, noiseDbm: noise)
    }

    func testMeasuredValuesComeFromThePoint() {
        let point = sample(x: 0.5, y: 0.5, rssi: -62, noise: -92)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .signal), -62)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .noise), -92)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .snr), 30)
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .apCount))
        XCTAssertNil(SurveyHeatLayer.measuredValue(point, layer: .interference))
    }

    func testBandAndThroughputComeFromThePoint() {
        let point = sample(
            x: 0.5, y: 0.5, rssi: -62, band: .band6, downloadMbps: 412.4)
        XCTAssertEqual(
            SurveyHeatLayer.measuredValue(point, layer: .band), WiFiBand.band6.rawValue)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .throughput), 412)

        let unlabelled = sample(x: 0.5, y: 0.5, rssi: -62)
        XCTAssertNil(SurveyHeatLayer.measuredValue(unlabelled, layer: .band))
        XCTAssertNil(SurveyHeatLayer.measuredValue(unlabelled, layer: .throughput))
    }

    func testBandLayerIsCategoricalAndNamed() {
        XCTAssertTrue(SurveyHeatLayer.band.isCategorical)
        XCTAssertFalse(SurveyHeatLayer.throughput.isCategorical)
        XCTAssertEqual(SurveyHeatLayer.band.unit, "")
        XCTAssertEqual(SurveyHeatLayer.throughput.unit, "Mbps")
        XCTAssertEqual(SurveyHeatLayer.bandIndex(forAccessPointBand: "2.4GHz"), 1)
        XCTAssertEqual(SurveyHeatLayer.bandIndex(forAccessPointBand: "5GHz"), 2)
        XCTAssertEqual(SurveyHeatLayer.bandIndex(forAccessPointBand: "6GHz"), 3)
        XCTAssertEqual(SurveyHeatLayer.bandIndex(forAccessPointBand: "nonsense"), 0)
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

    func testBandLayerPaintsTheStrongestPlacedAP() {
        let grid = request(
            layer: .band,
            accessPoints: [
                SurveyAccessPoint.new(x: 0.3, y: 0.5, band: "2.4GHz", txPowerDbm: 5),
                SurveyAccessPoint.new(x: 0.6, y: 0.5, band: "6GHz", txPowerDbm: 20),
            ],
            predictive: true
        ).build()
        XCTAssertEqual(center(grid), WiFiBand.band6.rawValue)
    }

    func testBandLayerPaintsTheNearestSurveyPoint() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -70, band: .band24),
            sample(x: 0.8, y: 0.5, rssi: -55, band: .band5),
        ]
        let grid = request(layer: .band, samples: samples).build()
        XCTAssertEqual(center(grid), WiFiBand.band5.rawValue)

        let unlabelled = request(
            layer: .band, samples: [sample(x: 0.5, y: 0.5, rssi: -60)]
        ).build()
        XCTAssertTrue(unlabelled.cells.allSatisfy { $0 == nil })
    }

    func testThroughputLayerInterpolatesMeasuredDownloadsOnly() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -60, downloadMbps: 200),
            sample(x: 0.8, y: 0.5, rssi: -60, downloadMbps: 400),
        ]
        let grid = request(layer: .throughput, samples: samples).build()
        // The middle cell centre is at x = 0.55, so it reads 330 Mbps: between
        // the two measured points and closer to the faster one.
        XCTAssertEqual(center(grid), 330)

        // No predicted throughput: a signal level is not a rate.
        let predicted = request(
            layer: .throughput, samples: samples,
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)], predictive: true
        ).build()
        XCTAssertTrue(predicted.cells.allSatisfy { $0 == nil })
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
