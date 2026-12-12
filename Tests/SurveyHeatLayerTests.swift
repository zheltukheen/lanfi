import XCTest

/// G9: the heatmap paints signal, noise, SNR, AP count and interference; the
/// measured ones come from the walk, the derived ones from the placed APs.
final class SurveyHeatLayerTests: XCTestCase {
    private func sample(
        id: String = UUID().uuidString, x: Double, y: Double, rssi: Int, noise: Int? = nil,
        band: WiFiBand? = nil, downloadMbps: Double? = nil, latency: Double? = nil,
        generation: WiFiStandard? = nil, upload: Double? = nil,
        responsiveness: Double? = nil, jitter: Double? = nil, txRate: Double? = nil,
        neighbors: Int? = nil, secondary: Int? = nil, loss: Double? = nil
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(timeIntervalSince1970: 1), downloadMbps: downloadMbps,
            latencyMilliseconds: latency, band: band, noiseDbm: noise,
            generation: generation, uploadMbps: upload,
            responsiveness: responsiveness, jitterMilliseconds: jitter,
            txRateMbps: txRate, neighborCount: neighbors, secondarySignalDbm: secondary,
            lossPercent: loss)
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

    /// NetSpot's secondary signal level: the second radio, measured at the
    /// point, with the same dBm semantics as the serving level.
    func testSecondarySignalIsAMeasuredLevel() {
        let point = sample(x: 0.5, y: 0.5, rssi: -58, secondary: -71)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .secondarySignal), -71)
        XCTAssertEqual(SurveyHeatLayer.secondarySignal.unit, "dBm")
        XCTAssertEqual(SurveyHeatLayer.secondarySignal.reading(-71), "-71 dBm")
        XCTAssertTrue(SurveyHeatLayer.secondarySignal.higherIsBetter)
        XCTAssertTrue(SurveyHeatLayer.secondarySignal.clampsToDbmRange)
        XCTAssertFalse(SurveyHeatLayer.secondarySignal.appliesWallLoss)
        XCTAssertFalse(SurveyHeatLayer.secondarySignal.isCategorical)

        let alone = sample(x: 0.5, y: 0.5, rssi: -58)
        XCTAssertNil(SurveyHeatLayer.measuredValue(alone, layer: .secondarySignal))
    }

    /// Packet loss is the active measurement NetSpot paints next to jitter:
    /// lower is better, in percent, and absent when the point was not measured.
    func testPacketLossReversesTheRampAndUsesPercent() {
        let point = sample(x: 0.5, y: 0.5, rssi: -58, loss: 20)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .packetLoss), 20)
        XCTAssertEqual(SurveyHeatLayer.packetLoss.unit, "%")
        XCTAssertEqual(SurveyHeatLayer.packetLoss.reading(20), "20 %")
        XCTAssertFalse(SurveyHeatLayer.packetLoss.higherIsBetter)
        XCTAssertFalse(SurveyHeatLayer.packetLoss.isCategorical)
        XCTAssertFalse(SurveyHeatLayer.packetLoss.appliesWallLoss)

        let unmeasured = sample(x: 0.5, y: 0.5, rssi: -58)
        XCTAssertNil(SurveyHeatLayer.measuredValue(unmeasured, layer: .packetLoss))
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

    func testGenerationComesFromThePointAsACategory() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, generation: .mode11ax)
        XCTAssertEqual(
            SurveyHeatLayer.measuredValue(point, layer: .generation),
            WiFiStandard.mode11ax.rawValue)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(
                sample(x: 0.5, y: 0.5, rssi: -60), layer: .generation))
        XCTAssertEqual(SurveyHeatLayer.generation.legendStyle, .generationSwatches)
        XCTAssertTrue(SurveyHeatLayer.generation.isCategorical)
        XCTAssertFalse(SurveyHeatLayer.generation.appliesWallLoss)
    }

    func testUploadComesFromThePointAsAMeasuredRate() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, upload: 42.4)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .upload), 42)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(sample(x: 0.5, y: 0.5, rssi: -60), layer: .upload))
        XCTAssertEqual(SurveyHeatLayer.upload.unit, "Mbps")
        XCTAssertTrue(SurveyHeatLayer.upload.isMeasured)
        XCTAssertFalse(SurveyHeatLayer.upload.appliesWallLoss)
    }

    func testNeighborCountIsAPointValueWithItsOwnWindow() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, neighbors: 4)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .neighbors), 4)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(
                sample(x: 0.5, y: 0.5, rssi: -60), layer: .neighbors))
        XCTAssertEqual(
            SurveyHeatLayer.neighbors.scale(from: [4]),
            HeatPalette.Scale(lower: 0, upper: 6))
    }

    func testTransmitRateComesFromThePoint() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, txRate: 866.4)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .txRate), 866)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(
                sample(x: 0.5, y: 0.5, rssi: -60), layer: .txRate))
        XCTAssertEqual(SurveyHeatLayer.txRate.unit, "Mbps")
        XCTAssertTrue(SurveyHeatLayer.txRate.higherIsBetter)
    }

    func testJitterComesFromThePointAndReadsLowAsGood() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, jitter: 12.6)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .jitter), 13)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(
                sample(x: 0.5, y: 0.5, rssi: -60), layer: .jitter))
        XCTAssertEqual(SurveyHeatLayer.jitter.unit, "ms")
        XCTAssertFalse(SurveyHeatLayer.jitter.higherIsBetter)
    }

    func testResponsivenessComesFromThePoint() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, responsiveness: 812.6)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .responsiveness), 813)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(
                sample(x: 0.5, y: 0.5, rssi: -60), layer: .responsiveness))
        XCTAssertEqual(SurveyHeatLayer.responsiveness.unit, "RPM")
        XCTAssertTrue(SurveyHeatLayer.responsiveness.higherIsBetter)
    }

    func testUploadIsMeasuredOnly() {
        var context = SurveyHeatContext(
            isPredictive: true, samples: [sample(x: 0.5, y: 0.5, rssi: -60, upload: 10)],
            accessPointCount: 1, requirement: SurveyRequirement(), hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.upload.availability(in: context), .measuredModeOnly)
        context.isPredictive = false
        XCTAssertEqual(SurveyHeatLayer.upload.availability(in: context), .available)
    }

    func testGenerationAvailabilityIsMeasuredOnly() {
        var context = SurveyHeatContext(
            isPredictive: true, samples: [sample(x: 0.5, y: 0.5, rssi: -60, generation: .mode11ax)],
            accessPointCount: 1, requirement: SurveyRequirement(), hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.generation.availability(in: context), .measuredModeOnly)
        context.isPredictive = false
        XCTAssertEqual(SurveyHeatLayer.generation.availability(in: context), .available)
        context.samples = [sample(x: 0.5, y: 0.5, rssi: -60)]
        XCTAssertEqual(
            SurveyHeatLayer.generation.availability(in: context), .needsSurveyPoints)
    }

    func testGenerationPaletteGivesEachStandardItsOwnColour() {
        let colours = (1...7).map { HeatPalette.phyRGB($0) }
        let keys = colours.map { "\($0.r),\($0.g),\($0.b)" }
        XCTAssertEqual(Set(keys).count, colours.count)
        XCTAssertEqual(HeatPalette.phyRGB(0).r, HeatPalette.phyRGB(99).r)
    }

    // MARK: - Semantics

    func testReadingUsesTheLayerUnit() {
        XCTAssertEqual(SurveyHeatLayer.signal.reading(-62), "-62 dBm")
        XCTAssertEqual(SurveyHeatLayer.snr.reading(28), "28 dB")
        XCTAssertEqual(SurveyHeatLayer.throughput.reading(412), "412 Mbps")
        XCTAssertEqual(SurveyHeatLayer.latency.reading(18), "18 ms")
        XCTAssertEqual(SurveyHeatLayer.responsiveness.reading(700), "700 RPM")
        XCTAssertEqual(SurveyHeatLayer.apCount.reading(3), "3")
        XCTAssertEqual(SurveyHeatLayer.band.reading(WiFiBand.band5.rawValue), "5 GHz")
        XCTAssertEqual(
            SurveyHeatLayer.generation.reading(WiFiStandard.mode11ax.rawValue), "11ax")
        XCTAssertEqual(SurveyHeatLayer.issues.reading(0), String(localized: "Pass"))
        XCTAssertEqual(SurveyHeatLayer.issues.reading(1), String(localized: "Issue"))
    }

    func testRampDirectionPerLayer() {
        for layer in SurveyHeatLayer.allCases {
            switch layer {
            case .noise, .latency, .issues, .jitter, .neighbors, .packetLoss, .coChannel,
                .channelLoad:
                XCTAssertFalse(layer.higherIsBetter, "\(layer) must reverse the ramp")
            default:
                XCTAssertTrue(layer.higherIsBetter, "\(layer) reads high as good")
            }
        }
    }

    /// Co-channel is a count at a point: it needs a measured walk, it reads the
    /// point's own number, and it never applies wall loss.
    func testCoChannelLayerReadsThePointCount() {
        var sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -50, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date())
        XCTAssertNil(SurveyHeatLayer.measuredValue(sample, layer: .coChannel))
        sample.coChannelNeighbors = 3
        XCTAssertEqual(SurveyHeatLayer.measuredValue(sample, layer: .coChannel), 3)
        XCTAssertEqual(SurveyHeatLayer.coChannel.reading(3), "3")
        XCTAssertFalse(SurveyHeatLayer.coChannel.appliesWallLoss)
        XCTAssertEqual(SurveyHeatLayer.coChannel.fixedScale?.upper, 4)

        let context = SurveyHeatContext(
            isPredictive: false, samples: [sample], accessPointCount: 0,
            requirement: .off, hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.coChannel.availability(in: context), .available)
        let predictive = SurveyHeatContext(
            isPredictive: true, samples: [sample], accessPointCount: 1,
            requirement: .off, hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.coChannel.availability(in: predictive), .measuredModeOnly)
    }

    /// Channel load is the stored airtime percentage: lower is better, it is a
    /// measured reading, and a wall does not change a channel's load.
    func testChannelLoadLayerReadsThePointPercent() {
        var sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -50, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date())
        XCTAssertNil(SurveyHeatLayer.measuredValue(sample, layer: .channelLoad))
        sample.channelUtilization = 45
        XCTAssertEqual(SurveyHeatLayer.measuredValue(sample, layer: .channelLoad), 45)
        XCTAssertEqual(SurveyHeatLayer.channelLoad.unit, "%")
        XCTAssertEqual(SurveyHeatLayer.channelLoad.reading(45), "45 %")
        XCTAssertFalse(SurveyHeatLayer.channelLoad.appliesWallLoss)
        XCTAssertTrue(SurveyHeatLayer.channelLoad.isMeasured)
        XCTAssertEqual(
            SurveyHeatLayer.channelLoad.scale(from: []),
            HeatPalette.Scale(lower: 0, upper: 100))
        XCTAssertGreaterThanOrEqual(SurveyHeatLayer.channelLoad.scale(from: [45]).lower, 0)

        let context = SurveyHeatContext(
            isPredictive: false, samples: [sample], accessPointCount: 0,
            requirement: .off, hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.channelLoad.availability(in: context), .available)
        var predictive = context
        predictive.isPredictive = true
        XCTAssertEqual(SurveyHeatLayer.channelLoad.availability(in: predictive), .measuredModeOnly)
    }

    func testChannelLoadLayerInterpolatesTheWalkWithoutWallLoss() {
        var low = sample(x: 0.2, y: 0.5, rssi: -60)
        low.channelUtilization = 20
        var high = sample(x: 0.8, y: 0.5, rssi: -60)
        high.channelUtilization = 60
        let grid = request(layer: .channelLoad, samples: [low, high]).build()
        let middle = center(grid)
        XCTAssertNotNil(middle)
        XCTAssertTrue((20...60).contains(middle ?? 0))

        let predicted = request(
            layer: .channelLoad, samples: [low, high],
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)], predictive: true
        ).build()
        XCTAssertTrue(predicted.cells.allSatisfy { $0 == nil })
    }

    func testWallLossOnlyWhereTheModelAppliesIt() {
        XCTAssertTrue(SurveyHeatLayer.signal.appliesWallLoss)
        XCTAssertTrue(SurveyHeatLayer.apCount.appliesWallLoss)
        XCTAssertTrue(SurveyHeatLayer.interference.appliesWallLoss)
        for layer in [SurveyHeatLayer.noise, .snr, .band, .throughput, .latency, .issues] {
            XCTAssertFalse(layer.appliesWallLoss, "\(layer)")
        }
    }

    func testLegendStyleMatchesTheDataType() {
        XCTAssertEqual(SurveyHeatLayer.band.legendStyle, .bandSwatches)
        XCTAssertEqual(SurveyHeatLayer.issues.legendStyle, .passIssue)
        XCTAssertEqual(SurveyHeatLayer.signal.legendStyle, .ramp)
        XCTAssertEqual(SurveyHeatLayer.latency.legendStyle, .ramp)
    }

    func testScaleFallsBackInTheLayersOwnUnit() {
        // Two latency readings must not land on the dBm ramp.
        let latency = SurveyHeatLayer.latency.scale(from: [20, 30])
        XCTAssertEqual(latency, HeatPalette.Scale(lower: 0, upper: 50))
        XCTAssertNotEqual(latency, HeatPalette.Scale.standard)

        XCTAssertEqual(
            SurveyHeatLayer.latency.scale(from: []),
            HeatPalette.Scale(lower: 0, upper: 200))
        XCTAssertEqual(
            SurveyHeatLayer.snr.scale(from: []), HeatPalette.Scale(lower: 0, upper: 40))
        XCTAssertEqual(
            SurveyHeatLayer.signal.scale(from: []), HeatPalette.Scale.standard)
    }

    func testRateAndLatencyWindowsNeverGoNegative() {
        XCTAssertGreaterThanOrEqual(SurveyHeatLayer.latency.scale(from: [10, 12]).lower, 0)
        XCTAssertGreaterThanOrEqual(SurveyHeatLayer.throughput.scale(from: [5, 8]).lower, 0)
        // Every measured rate and delay is non-negative, so its window must be too.
        for layer in [
            SurveyHeatLayer.upload, .txRate, .responsiveness, .jitter,
        ] {
            XCTAssertGreaterThanOrEqual(
                layer.scale(from: [5, 8]).lower, 0, "\(layer) printed a negative axis")
        }
    }

    func testFixedScalesWinOverReadings() {
        XCTAssertEqual(
            SurveyHeatLayer.issues.scale(from: [0, 1]), HeatPalette.Scale(lower: 0, upper: 1))
        XCTAssertEqual(
            SurveyHeatLayer.apCount.scale(from: [2]), HeatPalette.Scale(lower: 0, upper: 4))
    }

    func testAvailabilityNeedsItsOwnInput() {
        let base = SurveyHeatContext(
            isPredictive: false, samples: [], accessPointCount: 0,
            requirement: SurveyRequirement(), hasThroughputCurve: false)
        XCTAssertEqual(SurveyHeatLayer.signal.availability(in: base), .needsSurveyPoints)
        XCTAssertEqual(SurveyHeatLayer.apCount.availability(in: base), .predictiveModeOnly)
        XCTAssertEqual(SurveyHeatLayer.issues.availability(in: base), .needsRequirement)

        var predictive = base
        predictive.isPredictive = true
        XCTAssertEqual(
            SurveyHeatLayer.signal.availability(in: predictive), .needsPlacedAccessPoints)
        predictive.accessPointCount = 1
        XCTAssertEqual(SurveyHeatLayer.signal.availability(in: predictive), .available)

        var measured = base
        measured.samples = [sample(x: 0.5, y: 0.5, rssi: -60, noise: -90)]
        XCTAssertEqual(SurveyHeatLayer.noise.availability(in: measured), .available)
        XCTAssertEqual(SurveyHeatLayer.latency.availability(in: measured), .needsSurveyPoints)
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        measured.requirement = requirement
        XCTAssertEqual(SurveyHeatLayer.issues.availability(in: measured), .available)
    }

    // MARK: - Grid

    private func request(
        layer: SurveyHeatLayer, samples: [SurveySample] = [],
        accessPoints: [SurveyAccessPoint] = [], predictive: Bool = false,
        requirement: SurveyRequirement? = nil
    ) -> SurveyHeatmapRequest {
        SurveyHeatmapRequest(
            columns: 10, rows: 6, cellSize: 10, pixelWidth: 100, pixelHeight: 60,
            samples: samples, walls: [], obstacles: [], accessPoints: accessPoints,
            predictiveMode: predictive, planWidthMeters: 20, planHeightMeters: 12,
            layer: layer, requirement: requirement)
    }

    private func center(_ grid: SurveyHeatGrid) -> Int? {
        let column = grid.columns / 2
        let row = grid.rows / 2
        return grid.cells[row * grid.columns + column]
    }

    func testLatencyComesFromThePointAndSkipsPredictive() {
        let point = sample(x: 0.5, y: 0.5, rssi: -60, latency: 42.4)
        XCTAssertEqual(SurveyHeatLayer.measuredValue(point, layer: .latency), 42)
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(sample(x: 0.5, y: 0.5, rssi: -60), layer: .latency))
        let predictive = request(layer: .latency, samples: [point], predictive: true).build()
        XCTAssertTrue(predictive.cells.allSatisfy { $0 == nil })
    }

    func testLatencyLayerInterpolatesTheWalkWithoutWallLoss() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -60, latency: 20),
            sample(x: 0.8, y: 0.5, rssi: -60, latency: 60),
        ]
        let grid = request(layer: .latency, samples: samples).build()
        let middle = center(grid)
        XCTAssertNotNil(middle)
        XCTAssertTrue((20...60).contains(middle ?? 0))
    }

    func testIssueLayerJudgesAgainstTheRequirement() {
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        requirement.minRSSI = -60
        let failing = sample(x: 0.2, y: 0.5, rssi: -80)
        let passing = sample(x: 0.8, y: 0.5, rssi: -50)
        XCTAssertEqual(
            SurveyHeatLayer.measuredValue(
                failing, layer: .issues, requirement: requirement), 1)
        XCTAssertEqual(
            SurveyHeatLayer.measuredValue(
                passing, layer: .issues, requirement: requirement), 0)
        XCTAssertNil(SurveyHeatLayer.measuredValue(failing, layer: .issues))
        var off = requirement
        off.isEnabled = false
        XCTAssertNil(
            SurveyHeatLayer.measuredValue(failing, layer: .issues, requirement: off))

        let grid = request(
            layer: .issues, samples: [failing], requirement: requirement
        ).build()
        XCTAssertEqual(grid.cells.first { $0 != nil }, 1)
    }

    func testJudgeAgreesWithTheValidationReport() {
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        requirement.minRSSI = -60
        requirement.minSNR = 30
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -70, noise: -90),
            sample(x: 0.8, y: 0.5, rssi: -50, noise: -90),
        ]
        let report = SurveyValidator.evaluate(samples: samples, requirement: requirement)
        let judged = samples.filter {
            SurveyValidator.judge($0, requirement: requirement).isFailure
        }
        XCTAssertEqual(
            Set(report?.failures.map(\.sampleID) ?? []), Set(judged.map(\.id)))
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
