import XCTest

/// G13: the capacity estimate must rank generations sanely, use the AP's width
/// and leave an unknown generation unknown rather than guessing.
final class CapacityEstimatorTests: XCTestCase {
    func testRatesFollowGenerationAndWidth() {
        XCTAssertEqual(CapacityEstimator.singleStreamRate(generation: .mode11n, widthMHz: 20), 72)
        XCTAssertEqual(CapacityEstimator.singleStreamRate(generation: .mode11n, widthMHz: 40), 150)
        XCTAssertEqual(CapacityEstimator.singleStreamRate(generation: .mode11ac, widthMHz: 80), 433)
        XCTAssertEqual(CapacityEstimator.singleStreamRate(generation: .mode11ax, widthMHz: 160), 1201)
        XCTAssertEqual(CapacityEstimator.singleStreamRate(generation: .mode11be, widthMHz: 320), 2882)
        XCTAssertNil(CapacityEstimator.singleStreamRate(generation: .unknown, widthMHz: 80))
    }

    func testEstimateMultipliesStreamsAndTarget() throws {
        let network = makeNetwork(
            band: .band5, channel: 36, width: 80, generation: .mode11ax, signal: -55)
        let estimate = try XCTUnwrap(
            CapacityEstimator.estimate(for: network, targetMbps: 25))
        XCTAssertEqual(estimate.streams, 2)
        XCTAssertEqual(estimate.phyMbps, 1200)
        XCTAssertEqual(estimate.usableMbps, 660, accuracy: 0.1)
        XCTAssertEqual(estimate.clients, 26)
        XCTAssertEqual(
            CapacityEstimator.estimate(for: network, targetMbps: 25)?.clients,
            estimate.clients)
    }

    func testUnknownGenerationHasNoEstimate() {
        let network = makeNetwork(generation: .unknown)
        XCTAssertNil(CapacityEstimator.estimate(for: network))
    }
}
