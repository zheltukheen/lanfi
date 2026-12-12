import XCTest

@testable import LanFiCore

final class SurveyThroughputCurveTests: XCTestCase {
    private func sample(
        x: Double = 0.5, y: Double = 0.5, rssi: Int, band: WiFiBand? = .band5,
        downloadMbps: Double? = nil
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(timeIntervalSince1970: 1), downloadMbps: downloadMbps,
            band: band, noiseDbm: nil)
    }

    /// One measured point every 5 dB from -85 to -30, each 10 Mbps faster.
    private func ladder() -> [SurveySample] {
        stride(from: -85, through: -30, by: 5).enumerated().map { index, rssi in
            sample(
                x: Double(index) / 20, y: 0.5, rssi: rssi,
                downloadMbps: Double((index + 1) * 10))
        }
    }

    func testNoMeasurementsRefuses() {
        let curve = SurveyThroughputCurve.build(from: [
            sample(rssi: -60), sample(rssi: -70),
        ])
        XCTAssertEqual(curve.refusal, .noMeasurements)
        XCTAssertFalse(curve.isUsable)
        XCTAssertNil(curve.throughput(forRssi: -65))
        XCTAssertEqual(curve.pairCount, 0)
    }

    func testTooFewPairsRefuses() {
        let points = [
            sample(rssi: -80, downloadMbps: 20), sample(rssi: -60, downloadMbps: 60),
            sample(rssi: -40, downloadMbps: 200),
        ]
        let curve = SurveyThroughputCurve.build(from: points)
        XCTAssertEqual(curve.refusal, .tooFewPairs(have: 3, need: 12))
        XCTAssertFalse(curve.isUsable)
        XCTAssertNil(curve.throughput(forRssi: -60))
    }

    func testNarrowSpreadRefuses() {
        let points = (0..<12).map { index in
            sample(rssi: index.isMultiple(of: 2) ? -60 : -50, downloadMbps: 100)
        }
        let curve = SurveyThroughputCurve.build(from: points)
        XCTAssertEqual(curve.refusal, .narrowSpread(haveDb: 10, needDb: 25))
        XCTAssertFalse(curve.isUsable)
    }

    func testBucketsUseTheMedianOfThePointsInside() {
        var points = ladder().filter { $0.rssi != -80 }
        // Three points land in the -80 bucket: 20, 30 and 45 Mbps.
        points.append(sample(rssi: -80, downloadMbps: 20))
        points.append(sample(rssi: -80, downloadMbps: 30))
        points.append(sample(rssi: -80, downloadMbps: 45))
        let curve = SurveyThroughputCurve.build(from: points)
        XCTAssertTrue(curve.isUsable)
        let bucket = curve.buckets.first { $0.rssi == -80 }
        XCTAssertEqual(bucket?.mbps, 30)
        XCTAssertEqual(bucket?.count, 3)
        XCTAssertEqual(curve.pairCount, 14)
    }

    func testInterpolatesBetweenMeasuredBuckets() {
        let curve = SurveyThroughputCurve.build(from: ladder())
        XCTAssertTrue(curve.isUsable)
        XCTAssertEqual(curve.spreadDb, 55)
        // -85 is 10 Mbps, -80 is 20 Mbps: -82 sits 60% of the way up.
        XCTAssertEqual(curve.throughput(forRssi: -82) ?? .nan, 16, accuracy: 0.001)
        XCTAssertEqual(curve.throughput(forRssi: -85) ?? .nan, 10, accuracy: 0.001)
        XCTAssertEqual(curve.throughput(forRssi: -30) ?? .nan, 120, accuracy: 0.001)
    }

    func testPredictsNothingOutsideTheMeasuredRange() {
        let curve = SurveyThroughputCurve.build(from: ladder())
        XCTAssertNil(curve.throughput(forRssi: -20))
        XCTAssertNil(curve.throughput(forRssi: -95))
    }

    func testBandFilterKeepsOnlyThatBandsPairs() {
        let five = ladder()
        let six = (0..<3).map { index in
            sample(rssi: -70 + index * 5, band: .band6, downloadMbps: 300)
        }
        let fiveCurve = SurveyThroughputCurve.build(from: five + six, band: .band5)
        XCTAssertEqual(fiveCurve.pairCount, 12)
        XCTAssertEqual(fiveCurve.band, .band5)
        XCTAssertTrue(fiveCurve.isUsable)

        let sixCurve = SurveyThroughputCurve.build(from: five + six, band: .band6)
        XCTAssertEqual(sixCurve.pairCount, 3)
        XCTAssertEqual(sixCurve.refusal, .tooFewPairs(have: 3, need: 12))
    }

    private func predictiveRequest(curve: SurveyThroughputCurve?)
        -> SurveyHeatmapRequest
    {
        SurveyHeatmapRequest(
            columns: 12, rows: 12, cellSize: 1, pixelWidth: 12, pixelHeight: 12,
            samples: [], walls: [], obstacles: [],
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5, band: "5GHz")],
            predictiveMode: true, planWidthMeters: 12, planHeightMeters: 12,
            layer: .throughput, throughputCurve: curve)
    }

    func testPredictiveThroughputUsesTheMeasuredCurve() {
        let curve = SurveyThroughputCurve.build(from: ladder())
        let grid = predictiveRequest(curve: curve).build()
        let values = grid.cells.compactMap { $0 }
        XCTAssertFalse(values.isEmpty)
        XCTAssertGreaterThanOrEqual(values.min() ?? 0, 10)
        XCTAssertLessThanOrEqual(values.max() ?? 0, 120)
    }

    func testPredictiveThroughputIsEmptyWithoutAUsableCurve() {
        XCTAssertTrue(predictiveRequest(curve: nil).build().cells.allSatisfy { $0 == nil })
        let refused = SurveyThroughputCurve.build(from: [sample(rssi: -60, downloadMbps: 90)])
        XCTAssertTrue(
            predictiveRequest(curve: refused).build().cells.allSatisfy { $0 == nil })
    }

    func testRequestKeyChangesWithTheCurve() {
        let curve = SurveyThroughputCurve.build(from: ladder())
        XCTAssertNotEqual(
            predictiveRequest(curve: nil).key, predictiveRequest(curve: curve).key)
    }

    private func measuredRequest(_ samples: [SurveySample]) -> SurveyHeatmapRequest {
        SurveyHeatmapRequest(
            columns: 10, rows: 10, cellSize: 1, pixelWidth: 10, pixelHeight: 10,
            samples: samples, walls: [], obstacles: [], accessPoints: [],
            predictiveMode: false, planWidthMeters: 10, planHeightMeters: 10,
            layer: .throughput)
    }

    func testMeasuredThroughputStillComesFromThePoints() {
        let samples = [
            sample(x: 0.2, y: 0.5, rssi: -60, downloadMbps: 300),
            sample(x: 0.8, y: 0.5, rssi: -70, downloadMbps: 150),
        ]
        let values = measuredRequest(samples).build().cells.compactMap { $0 }
        XCTAssertFalse(values.isEmpty)
        XCTAssertGreaterThanOrEqual(values.min() ?? 0, 150)
        XCTAssertLessThanOrEqual(values.max() ?? 0, 300)

        let unmeasured = measuredRequest([
            sample(x: 0.2, y: 0.5, rssi: -60), sample(x: 0.8, y: 0.5, rssi: -70),
        ])
        XCTAssertTrue(unmeasured.build().cells.allSatisfy { $0 == nil })
    }

    func testSignatureChangesWithRangeAndRefusal() {
        let samples = (0..<12).map { index in
            SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: -80 + index * 3, ssid: "S",
                bssid: "B", recordedAt: Date(), downloadMbps: Double(100 + index * 10),
                band: .band5)
        }
        let usable = SurveyThroughputCurve.build(from: samples, band: .band5)
        XCTAssertTrue(usable.isUsable)
        let refused = SurveyThroughputCurve(
            band: usable.band, buckets: usable.buckets, pairCount: usable.pairCount,
            rssiRange: usable.rssiRange, spreadDb: usable.spreadDb,
            refusal: .narrowSpread(haveDb: 1, needDb: SurveyThroughputCurve.minSpreadDb))
        XCTAssertNotEqual(usable.signature, refused.signature)
    }

    func testAccessibilityPointsCarryBucketLevelsAndRates() {
        var samples: [SurveySample] = []
        for index in 0..<14 {
            samples.append(
                SurveySample(
                    id: UUID(), x: 0.5, y: 0.5, rssi: -90 + index * 3, ssid: "S", bssid: "B",
                    recordedAt: Date(), downloadMbps: Double(100 + index * 10)))
        }
        let curve = SurveyThroughputCurve.build(from: samples)
        XCTAssertTrue(curve.isUsable)
        XCTAssertEqual(curve.accessibilityPoints.count, curve.buckets.count)
        XCTAssertEqual(curve.accessibilityPoints.map(\.rssi), curve.buckets.map { Double($0.rssi) })
        XCTAssertEqual(curve.accessibilityPoints.map(\.mbps), curve.buckets.map(\.mbps))
    }

    func testAccessibilityPointsAreEmptyWithoutMeasurements() {
        let curve = SurveyThroughputCurve.build(from: [])
        XCTAssertFalse(curve.isUsable)
        XCTAssertTrue(curve.accessibilityPoints.isEmpty)
    }
}
