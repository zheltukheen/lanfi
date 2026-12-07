import Foundation
import LanFiCore
import XCTest

final class SignalSmoothingTests: XCTestCase {
    // MARK: - Kalman filter

    func testKalmanConvergesOnAStep() {
        var filter = KalmanFilter1D()
        for _ in 0..<5 { filter.add(-60) }
        for _ in 0..<20 { filter.add(-45) }
        XCTAssertEqual(filter.estimate ?? .nan, -45, accuracy: 2)
    }

    func testKalmanReducesTheSpreadOfAlternatingNoise() {
        var filter = KalmanFilter1D()
        let readings = (0..<60).map { index in index.isMultiple(of: 2) ? -60.0 : -54.0 }
        let output = readings.map { filter.add($0) }
        let inputSpread = spread(readings.suffix(40))
        let outputSpread = spread(output.suffix(40))
        XCTAssertGreaterThan(inputSpread, 2.5)
        XCTAssertLessThan(outputSpread, inputSpread / 2)
    }

    func testKalmanMovesLessOnOneSpikeThanTheFixedEMA() {
        var filter = KalmanFilter1D()
        for _ in 0..<10 { filter.add(-60) }
        let before = filter.estimate ?? .nan
        filter.add(-40)
        let kalmanMove = abs((filter.estimate ?? .nan) - before)

        var ema = SignalLocator()
        for second in 0..<10 { ema.ingest(rssi: -60, at: Date(timeIntervalSince1970: Double(second))) }
        let emaBefore = ema.state.smoothedRSSI ?? .nan
        ema.ingest(rssi: -40, at: Date(timeIntervalSince1970: 10))
        let emaMove = abs((ema.state.smoothedRSSI ?? .nan) - emaBefore)

        XCTAssertGreaterThan(emaMove, kalmanMove)
        XCTAssertLessThan(kalmanMove, 5)
    }

    func testKalmanFollowsALongerGapFaster() {
        var quick = KalmanFilter1D()
        var slow = KalmanFilter1D()
        for _ in 0..<10 {
            quick.add(-70, elapsed: 0.25)
            slow.add(-70, elapsed: 20)
        }
        quick.add(-50, elapsed: 0.25)
        slow.add(-50, elapsed: 20)
        // A reading after a long silence is carried by a wider prediction, so
        // it pulls the estimate further than one taken a quarter-second later.
        XCTAssertGreaterThan(slow.estimate ?? .nan, quick.estimate ?? .nan)
    }

    // MARK: - Hysteresis

    func testHysteresisIgnoresSmallWobble() {
        var hysteresis = HysteresisEMA()
        var ema = SignalLocator()
        var hysteresisSpread: [Double] = []
        var emaSpread: [Double] = []
        for index in 0..<60 {
            let reading = index.isMultiple(of: 2) ? -60 : -56
            hysteresisSpread.append(hysteresis.add(Double(reading)))
            ema.ingest(rssi: reading, at: Date(timeIntervalSince1970: Double(index)))
            emaSpread.append(ema.state.smoothedRSSI ?? .nan)
        }
        XCTAssertLessThan(spread(hysteresisSpread.suffix(40)), spread(emaSpread.suffix(40)))
        XCTAssertLessThan(spread(hysteresisSpread.suffix(40)), 2)
    }

    func testHysteresisFollowsARealMove() {
        var hysteresis = HysteresisEMA()
        for _ in 0..<10 { hysteresis.add(-70) }
        for _ in 0..<3 { hysteresis.add(-55) }
        XCTAssertGreaterThan(hysteresis.value ?? .nan, -70 + 10)
    }

    // MARK: - Locator wiring

    func testDefaultSmoothingIsTheFixedEMA() {
        let locator = SignalLocator()
        XCTAssertEqual(locator.smoothing, .exponential)
        XCTAssertEqual(locator.smoothingFactor, 0.25, accuracy: 0.0001)

        var copy = locator
        copy.ingest(rssi: -60, at: Date(timeIntervalSince1970: 0))
        copy.ingest(rssi: -50, at: Date(timeIntervalSince1970: 1))
        XCTAssertEqual(copy.state.smoothedRSSI ?? .nan, -57.5, accuracy: 0.0001)
    }

    func testLocatorKalmanModeSmoothsAndResets() {
        var locator = SignalLocator(smoothing: .kalman)
        for second in 0..<30 {
            locator.ingest(
                rssi: second.isMultiple(of: 2) ? -64 : -56,
                at: Date(timeIntervalSince1970: Double(second)))
        }
        XCTAssertEqual(locator.smoothing, .kalman)
        let smoothed = locator.state.smoothedRSSI ?? .nan
        XCTAssertLessThan(abs(smoothed - (-60)), 2)

        locator.reset()
        XCTAssertNil(locator.state.smoothedRSSI)
        locator.ingest(rssi: -30, at: Date(timeIntervalSince1970: 60))
        XCTAssertEqual(locator.state.smoothedRSSI ?? .nan, -30, accuracy: 0.0001)
    }

    func testLostReadingClearsEveryFilter() {
        var locator = SignalLocator(smoothing: .hysteresis)
        locator.ingest(rssi: -60, at: Date(timeIntervalSince1970: 0))
        locator.tick(at: Date(timeIntervalSince1970: 10))
        XCTAssertTrue(locator.state.isLost)
        XCTAssertNil(locator.state.smoothedRSSI)

        locator.ingest(rssi: -40, at: Date(timeIntervalSince1970: 11))
        XCTAssertEqual(locator.state.smoothedRSSI ?? .nan, -40, accuracy: 0.0001)
    }

    // MARK: - Helpers

    private func spread<S: Sequence>(_ values: S) -> Double where S.Element == Double {
        let numbers = Array(values)
        guard let low = numbers.min(), let high = numbers.max() else { return 0 }
        return high - low
    }
}
