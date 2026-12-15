import XCTest
@testable import LanFiCore

final class CorridorHandoffLogTests: XCTestCase {
    private func sample(_ offset: TimeInterval, bssid: String, rssi: Int) -> MonitorSample {
        MonitorSample(
            at: Date(timeIntervalSince1970: 1_000 + offset), bssid: bssid, ssid: "Office",
            rssi: rssi, channel: 36, band: "5GHz", security: "WPA3 Personal")
    }

    func testRecordsDwellAndSignalAtEachHandoff() {
        let samples = [
            sample(0, bssid: "AA:00:00:00:00:01", rssi: -60),
            sample(10, bssid: "AA:00:00:00:00:01", rssi: -74),
            sample(40, bssid: "AA:00:00:00:00:02", rssi: -58),
            sample(50, bssid: "AA:00:00:00:00:02", rssi: -70),
            sample(90, bssid: "AA:00:00:00:00:01", rssi: -55),
        ]
        let log = CorridorHandoffLog.build(samples: samples)
        XCTAssertEqual(log.steps.count, 2)
        let first = log.steps[0]
        XCTAssertEqual(first.fromBSSID, "AA:00:00:00:00:01")
        XCTAssertEqual(first.toBSSID, "AA:00:00:00:00:02")
        XCTAssertEqual(first.rssiAtHandoff, -74)
        XCTAssertEqual(first.rssiAfter, -58)
        XCTAssertEqual(first.dwellSeconds, 40)
        // 30 s passed between the last sample on the old BSSID and the first on
        // the new one, so the handoff gap is recorded, not hidden.
        XCTAssertEqual(first.gapSeconds, 30)
        XCTAssertEqual(log.steps[1].dwellSeconds, 50)
        XCTAssertEqual(log.typicalHandoffRSSI, -74)
        XCTAssertEqual(log.sampleCount, 5)
        XCTAssertEqual(log.observedSeconds, 90)
    }

    func testPauseIsCountedApartFromHandoffs() {
        let samples = [
            sample(0, bssid: "B1", rssi: -60),
            sample(5, bssid: "B1", rssi: -62),
            sample(400, bssid: "B2", rssi: -64),
        ]
        let log = CorridorHandoffLog.build(samples: samples)
        XCTAssertEqual(log.pauseCount, 1)
        XCTAssertEqual(log.steps.count, 1)
        XCTAssertEqual(log.steps.first?.gapSeconds, 395)
        // A long gap is a walk pause, not a measured weak landing.
        XCTAssertFalse(log.steps.first?.isWeakLanding ?? true)
    }

    func testWeakLandingAndDropAreFlagged() {
        let samples = [
            sample(0, bssid: "C1", rssi: -70),
            sample(20, bssid: "C2", rssi: -85),
        ]
        let log = CorridorHandoffLog.build(samples: samples)
        XCTAssertTrue(log.steps.first?.isWeakLanding ?? false)
        XCTAssertTrue(log.steps.first?.isDrop ?? false)
    }

    /// Moving to another SSID is a new association, not a roam. The log skips
    /// that step, names the latest network, and measures the next dwell on it.
    func testAnotherSSIDIsNotAHandoff() {
        let office = [
            sample(0, bssid: "D1", rssi: -60),
            sample(10, bssid: "D1", rssi: -70),
        ]
        let cafe = [
            MonitorSample(
                at: Date(timeIntervalSince1970: 1_020), bssid: "E1", ssid: "Cafe",
                rssi: -55, channel: 6, band: "2.4GHz", security: "Open"),
            MonitorSample(
                at: Date(timeIntervalSince1970: 1_030), bssid: "E2", ssid: "Cafe",
                rssi: -65, channel: 6, band: "2.4GHz", security: "Open"),
        ]
        let log = CorridorHandoffLog.build(samples: office + cafe)
        XCTAssertEqual(log.steps.count, 1)
        XCTAssertEqual(log.steps.first?.fromBSSID, "E1")
        XCTAssertEqual(log.steps.first?.toBSSID, "E2")
        XCTAssertEqual(log.steps.first?.dwellSeconds, 10)
        XCTAssertEqual(log.ssid, "Cafe")
    }

    func testEmptySamplesProduceAnEmptyLog() {
        XCTAssertTrue(CorridorHandoffLog.build(samples: []).isEmpty)
    }
}
