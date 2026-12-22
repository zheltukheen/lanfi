import XCTest
@testable import LanFiCore

final class ScanCadenceTests: XCTestCase {
    func testEditableIntervalMatchesStoredRange() {
        XCTAssertEqual(ScanCadence.parse(" 0,5 "), 0.5)
        XCTAssertEqual(ScanCadence.parse("2.75"), 2.75)
        XCTAssertEqual(ScanCadence.parse("60"), 60)
        for value in ["", "NaN", "inf", "-1", "0.49", "60.1", "1,2.3"] {
            XCTAssertNil(ScanCadence.parse(value))
        }
    }

    func testMenuRetainsCustomIntervalExactlyOnce() {
        XCTAssertEqual(ScanCadence.choices(including: 2.5), [1, 2, 2.5, 3, 5, 10, 30, 60])
        XCTAssertEqual(ScanCadence.choices(including: 2), [1, 2, 3, 5, 10, 30, 60])
    }

    func testForegroundUsesBaseInterval() {
        let cadence = ScanCadence(
            baseInterval: 3, reduceInBackground: true, lowPowerMode: false)
        XCTAssertEqual(cadence.interval(isForeground: true), 3)
    }

    func testBackgroundSlowsToFifteenSeconds() {
        let cadence = ScanCadence(
            baseInterval: 3, reduceInBackground: true, lowPowerMode: false)
        XCTAssertEqual(cadence.interval(isForeground: false), 15)
    }

    func testLowPowerSlowsToThirtySeconds() {
        let cadence = ScanCadence(
            baseInterval: 3, reduceInBackground: true, lowPowerMode: true)
        XCTAssertEqual(cadence.interval(isForeground: false), 30)
        XCTAssertEqual(cadence.interval(isForeground: true), 30)
    }

    func testLongerBaseIntervalIsPreserved() {
        let cadence = ScanCadence(
            baseInterval: 60, reduceInBackground: true, lowPowerMode: true)
        XCTAssertEqual(cadence.interval(isForeground: false), 60)
    }

    func testReductionCanBeDisabled() {
        let cadence = ScanCadence(
            baseInterval: 3, reduceInBackground: false, lowPowerMode: true)
        XCTAssertEqual(cadence.interval(isForeground: false), 3)
    }

    func testIntervalIsCapped() {
        let cadence = ScanCadence(
            baseInterval: 1_000, reduceInBackground: true, lowPowerMode: false)
        XCTAssertEqual(cadence.interval(isForeground: false), 300)
    }
}
