import XCTest

final class SurveyHeatmapTests: XCTestCase {
    func testPlanAndGridShareTheFittedRectangle() {
        let canvas = CGRect(x: 10, y: 20, width: 400, height: 200)
        let plan = SurveyHeatGeometry.fittedRect(imageSize: CGSize(width: 50, height: 100), in: canvas)
        XCTAssertEqual(plan, CGRect(x: 160, y: 20, width: 100, height: 200))
        XCTAssertEqual(
            SurveyHeatGeometry.rect(column: 1, row: 1, in: plan, columns: 2, rows: 2),
            CGRect(x: 210, y: 120, width: 50, height: 100))
        XCTAssertEqual(SurveyHeatGeometry.fittedRect(imageSize: nil, in: canvas), canvas)
        XCTAssertEqual(SurveyHeatGeometry.fittedRect(imageSize: .zero, in: canvas), canvas)
    }

    func testExportPreservesExtremePlanProportionsWithinBitmapBudget() {
        XCTAssertEqual(SurveyHeatGeometry.exportSize(aspect: 0.05), CGSize(width: 1600, height: 80))
        XCTAssertEqual(SurveyHeatGeometry.exportSize(aspect: 40), CGSize(width: 80, height: 3200))
        XCTAssertEqual(SurveyHeatGeometry.exportSize(aspect: 0.75), CGSize(width: 1600, height: 1200))
    }

    private func sample(
        id: UUID = UUID(), x: Double = 0.5, y: Double = 0.5, rssi: Int = -50,
        noise: Int? = nil, band: WiFiBand? = nil, download: Double? = nil,
        latency: Double? = nil, generation: WiFiStandard? = nil, upload: Double? = nil,
        responsiveness: Double? = nil, jitter: Double? = nil, txRate: Double? = nil,
        neighbors: Int? = nil, secondary: Int? = nil, loss: Double? = nil
    ) -> SurveySample {
        SurveySample(
            id: id, x: x, y: y, rssi: rssi, ssid: "Office", bssid: "AA:BB:CC:DD:EE:01",
            recordedAt: Date(), downloadMbps: download, latencyMilliseconds: latency,
            band: band, noiseDbm: noise, generation: generation, uploadMbps: upload,
            responsiveness: responsiveness, jitterMilliseconds: jitter,
            txRateMbps: txRate, neighborCount: neighbors, secondarySignalDbm: secondary,
            lossPercent: loss)
    }

    private func request(
        samples: [SurveySample] = [], accessPoints: [SurveyAccessPoint] = [],
        predictive: Bool = false, layer: SurveyHeatLayer = .signal,
        threshold: Int = SurveyHeatLayer.apCountThresholdDbm,
        selectedAccessPointID: UUID? = nil
    ) -> SurveyHeatmapRequest {
        SurveyHeatmapRequest(
            columns: 4, rows: 4, cellSize: 25, pixelWidth: 100, pixelHeight: 100,
            samples: samples, walls: [], obstacles: [], accessPoints: accessPoints,
            predictiveMode: predictive, planWidthMeters: 30, planHeightMeters: 30,
            layer: layer, apCountThresholdDbm: threshold,
            selectedAccessPointID: selectedAccessPointID)
    }
    func testRequestBuildsGridFromSamples() {
        let sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -50, ssid: "Office",
            bssid: "AA:BB:CC:DD:EE:01", recordedAt: Date())
        let request = SurveyHeatmapRequest(
            columns: 2, rows: 2, cellSize: 50, pixelWidth: 100, pixelHeight: 100,
            samples: [sample], walls: [], obstacles: [], accessPoints: [],
            predictiveMode: false, planWidthMeters: 30, planHeightMeters: 30)

        let grid = request.build()
        XCTAssertEqual(grid.columns, 2)
        XCTAssertEqual(grid.rows, 2)
        XCTAssertEqual(grid.cells.count, 4)
        XCTAssertNotNil(grid.cells[0])
    }

    func testKeyChangesWhenSampleRSSIChanges() {
        func request(rssi: Int) -> SurveyHeatmapRequest {
            let sample = SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: rssi, ssid: "Office",
                bssid: "AA:BB:CC:DD:EE:01", recordedAt: Date())
            return SurveyHeatmapRequest(
                columns: 2, rows: 2, cellSize: 50, pixelWidth: 100, pixelHeight: 100,
                samples: [sample], walls: [], obstacles: [], accessPoints: [],
                predictiveMode: false, planWidthMeters: 30, planHeightMeters: 30)
        }

        XCTAssertNotEqual(request(rssi: -50).key, request(rssi: -70).key)
    }

    func testKeyChangesWhenTheSecondarySignalChanges() {
        let first = sample(rssi: -50, secondary: -65)
        let second = sample(id: first.id, rssi: -50, secondary: -80)
        XCTAssertNotEqual(
            request(samples: [first], layer: .secondarySignal).key,
            request(samples: [second], layer: .secondarySignal).key)
    }

    func testKeyChangesWhenPacketLossChanges() {
        let first = sample(rssi: -50, loss: 0)
        let second = sample(id: first.id, rssi: -50, loss: 40)
        XCTAssertNotEqual(
            request(samples: [first], layer: .packetLoss).key,
            request(samples: [second], layer: .packetLoss).key)
    }

    func testSecondarySignalPaintsMeasuredCells() {
        let grid = request(samples: [sample(rssi: -55, secondary: -70)], layer: .secondarySignal)
            .build()
        XCTAssertTrue(grid.cells.compactMap { $0 }.contains(-70))
    }

    func testStreamYieldsPartialGridsBeforeCompletion() async {
        let sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -50, ssid: "Office",
            bssid: "AA:BB:CC:DD:EE:01", recordedAt: Date())
        let request = SurveyHeatmapRequest(
            columns: 2, rows: 3, cellSize: 50, pixelWidth: 100, pixelHeight: 150,
            samples: [sample], walls: [], obstacles: [], accessPoints: [],
            predictiveMode: false, planWidthMeters: 30, planHeightMeters: 30)

        var grids: [SurveyHeatGrid] = []
        for await grid in request.stream(chunkRows: 1) {
            grids.append(grid)
        }

        XCTAssertGreaterThanOrEqual(grids.count, 2)
        XCTAssertEqual(grids.last?.cells.compactMap { $0 }.count, 6)
        XCTAssertEqual(grids.first?.cells.compactMap { $0 }.count, 2)
    }

    func testPredictiveRequestUsesAccessPoint() {
        let ap = SurveyAccessPoint.new(x: 0.5, y: 0.5, band: "5GHz", channel: 36, txPowerDbm: 20)
        let request = SurveyHeatmapRequest(
            columns: 2, rows: 2, cellSize: 50, pixelWidth: 100, pixelHeight: 100,
            samples: [], walls: [], obstacles: [], accessPoints: [ap],
            predictiveMode: true, planWidthMeters: 30, planHeightMeters: 30)

        let grid = request.build()
        XCTAssertEqual(grid.cells.compactMap { $0 }.count, 4)
    }

    /// A plan stretched across a wide pane covers fewer metres vertically than
    /// horizontally. Using the width for both axes made the predicted distance
    /// too long and painted weak coverage over a room that is actually close.
    func testPredictorUsesSeparateHorizontalAndVerticalScales() {
        let ap = SurveyAccessPoint.new(x: 0.5, y: 0.5, band: "5GHz", channel: 36, txPowerDbm: 20)
        let square = SurveyPredictor.estimate(
            x: 0.5, y: 1.0, accessPoints: [ap], walls: [], obstacles: [],
            planWidthMeters: 30, planHeightMeters: 30)
        let stretched = SurveyPredictor.estimate(
            x: 0.5, y: 1.0, accessPoints: [ap], walls: [], obstacles: [],
            planWidthMeters: 30, planHeightMeters: 6)
        XCTAssertNotNil(square)
        XCTAssertNotNil(stretched)
        XCTAssertGreaterThan(stretched ?? 0, square ?? 0)
    }

    func testKeyChangesWithEverySampleField() {
        let id = UUID()
        let base = request(samples: [sample(id: id)]).key
        XCTAssertNotEqual(base, request(samples: [sample(id: id, noise: -90)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, band: .band5)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, download: 120)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, latency: 25)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, generation: .mode11ax)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, upload: 80)]).key)
        XCTAssertNotEqual(
            base, request(samples: [sample(id: id, responsiveness: 700)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, jitter: 8)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, txRate: 866)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, neighbors: 3)]).key)
        XCTAssertNotEqual(base, request(samples: [sample(id: id, rssi: -70)]).key)
    }

    func testKeyChangesWithAntennaAndThreshold() {
        let ap = SurveyAccessPoint.new(x: 0.5, y: 0.5, pattern: .omni)
        var directional = ap
        directional.pattern = .directional
        directional.headingDegrees = 90
        XCTAssertNotEqual(
            request(accessPoints: [ap]).key, request(accessPoints: [directional]).key)
        XCTAssertNotEqual(
            request(accessPoints: [ap], threshold: -70).key,
            request(accessPoints: [ap], threshold: -80).key)
    }

    func testNeighborLayerPaintsTheNearestCount() {
        let point = sample(neighbors: 3)
        let measured = request(samples: [point], layer: .neighbors).build()
        XCTAssertEqual(measured.cells.first { $0 != nil }, 3)
        let predictive = request(
            samples: [point], accessPoints: [.new(x: 0.5, y: 0.5)], predictive: true,
            layer: .neighbors
        ).build()
        XCTAssertTrue(predictive.cells.allSatisfy { $0 == nil })
    }

    func testGenerationLayerPaintsTheNearestPointAndStaysMeasured() {
        let point = sample(x: 0.5, y: 0.5, generation: .mode11ac)
        let measured = request(samples: [point], layer: .generation).build()
        XCTAssertEqual(measured.cells.first { $0 != nil }, WiFiStandard.mode11ac.rawValue)
        let predictive = request(
            samples: [point], accessPoints: [.new(x: 0.5, y: 0.5)], predictive: true,
            layer: .generation
        ).build()
        XCTAssertTrue(predictive.cells.allSatisfy { $0 == nil })
    }

    func testUploadLayerInterpolatesMeasuredUploadsOnly() {
        let point = sample(upload: 55)
        let measured = request(samples: [point], layer: .upload).build()
        XCTAssertEqual(measured.cells.first { $0 != nil }, 55)
        let predictive = request(
            samples: [point], accessPoints: [.new(x: 0.5, y: 0.5)], predictive: true,
            layer: .upload
        ).build()
        XCTAssertTrue(predictive.cells.allSatisfy { $0 == nil })
    }

    func testPredictiveSignalWithoutAPIsEmpty() {
        let grid = request(samples: [sample()], predictive: true).build()
        XCTAssertTrue(grid.cells.allSatisfy { $0 == nil })
    }

    func testConfidenceUsesTheConfiguredRadius() {
        let point = sample(x: 0.5, y: 0.5)
        XCTAssertEqual(
            SurveyHeatConfidence.value(
                x: 0.5, y: 1.0, samples: [point], planWidthMeters: 10,
                planHeightMeters: 10, radius: 10), 0.5, accuracy: 0.0001)
    }

    func testSelectedAccessPointNarrowsAPrediction() {
        let near = SurveyAccessPoint.new(x: 0.1, y: 0.5, txPowerDbm: 20)
        let far = SurveyAccessPoint.new(x: 0.9, y: 0.5, txPowerDbm: 0)
        let all = request(accessPoints: [near, far], predictive: true)
        let onlyFar = request(
            accessPoints: [near, far], predictive: true, selectedAccessPointID: far.id)
        XCTAssertNotEqual(all.key, onlyFar.key)
        XCTAssertGreaterThan(
            all.build().cells[0] ?? 0, onlyFar.build().cells[0] ?? 0)
    }

    func testCellsFillTheDrawnRect() {
        let rect = CGRect(x: 10, y: 20, width: 101, height: 61)
        let last = SurveyHeatGeometry.rect(
            column: 9, row: 5, in: rect, columns: 10, rows: 6)
        XCTAssertEqual(last.maxX, rect.maxX, accuracy: 0.0001)
        XCTAssertEqual(last.maxY, rect.maxY, accuracy: 0.0001)
        XCTAssertEqual(
            SurveyHeatGeometry.center(column: 0, row: 0, columns: 4, rows: 2).x, 0.125)
        XCTAssertEqual(
            SurveyHeatGeometry.center(column: 0, row: 0, columns: 4, rows: 2).y, 0.25)
    }

    func testConfidenceFadesWithDistanceAndHonoursBothPlanScales() {
        let point = sample(x: 0.5, y: 0.5)
        XCTAssertEqual(
            SurveyHeatConfidence.value(
                x: 0.5, y: 0.5, samples: [point], planWidthMeters: 10,
                planHeightMeters: 10), 1, accuracy: 0.0001)
        XCTAssertEqual(
            SurveyHeatConfidence.value(
                x: 0.5, y: 1.0, samples: [point], planWidthMeters: 10,
                planHeightMeters: 10), 0, accuracy: 0.0001)
        XCTAssertEqual(
            SurveyHeatConfidence.value(
                x: 0.5, y: 1.0, samples: [point], planWidthMeters: 10,
                planHeightMeters: 1), 0.9, accuracy: 0.0001)
        XCTAssertEqual(
            SurveyHeatConfidence.value(
                x: 2.0, y: 2.0, samples: [point], planWidthMeters: 10,
                planHeightMeters: 10), 0, accuracy: 0.0001)
    }

    func testAccessibilityPointsAverageBandsAndSkipEmptyOnes() {
        // 4 rows x 2 columns; the second row band is empty and must stay a gap.
        let grid = SurveyHeatGrid(
            columns: 2, rows: 4,
            cells: [-40, -60, nil, nil, -50, -70, -90, nil])
        let points = grid.accessibilityPoints(layer: .signal, limit: 4)
        XCTAssertEqual(points.count, 3)
        for (point, expected) in zip(points.map(\.position), [0.125, 0.625, 0.875]) {
            XCTAssertEqual(point, expected, accuracy: 0.0001)
        }
        for (point, expected) in zip(points.map(\.value), [-50.0, -60.0, -90.0]) {
            XCTAssertEqual(point, expected, accuracy: 0.0001)
        }
    }

    func testAccessibilityPointsTakeTheModalValueForCategoricalLayers() {
        let grid = SurveyHeatGrid(
            columns: 3, rows: 1, cells: [2, 2, 3])
        let points = grid.accessibilityPoints(layer: .band, limit: 1)
        XCTAssertEqual(points.count, 1)
        XCTAssertEqual(points.first?.value ?? 0, 2, accuracy: 0.0001)
    }

    func testAccessibilityPointsRespectTheLimit() {
        let grid = SurveyHeatGrid(
            columns: 1, rows: 100,
            cells: Array(repeating: -50, count: 100))
        XCTAssertEqual(grid.accessibilityPoints(layer: .signal).count, 20)
        XCTAssertEqual(grid.accessibilityPoints(layer: .signal, limit: 5).count, 5)
    }
}
