import XCTest

@testable import LanFi

final class SpeedTestPresentationTests: XCTestCase {
    private func measurement(
        down: Double?, up: Double?, latency: Double?, responsiveness: Double?,
        at date: Date, network: SpeedTestNetwork?
    ) -> ThroughputMeasurement {
        ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: down, uploadMbps: up, latencyMilliseconds: latency,
                responsiveness: responsiveness, testedAt: date),
            network: network)
    }

    func testConnectionDetailBuildsAPContextAndKeepsLegacyMissing() {
        let full = SpeedTestNetwork(
            ssid: "Home", bssid: "AA:BB:CC:DD:EE:01", interface: "en0", band: .band5,
            channel: 36)
        let detail = full.connectionDetail ?? ""
        XCTAssertTrue(detail.contains("AA:BB:CC:DD:EE:01"))
        XCTAssertTrue(detail.contains("en0"))
        XCTAssertTrue(detail.contains("5GHz"))
        XCTAssertTrue(detail.contains("36"))

        let legacy = SpeedTestNetwork(ssid: "Home", bssid: nil)
        XCTAssertNil(legacy.connectionDetail)
    }

    func testSummaryKeepsAveragesAndDeltasInsideOneGroup() {
        let home = SpeedTestNetwork(
            ssid: "Home", bssid: "AA:BB:CC:DD:EE:01", interface: "en0", band: .band5,
            channel: 36)
        let homeOtherAP = SpeedTestNetwork(
            ssid: "Home", bssid: "AA:BB:CC:DD:EE:02", interface: "en0", band: .band5,
            channel: 36)
        let office = SpeedTestNetwork(ssid: "Office", bssid: "AA:BB:CC:DD:EE:03")
        let now = Date(timeIntervalSince1970: 100_000)
        let history = [
            measurement(
                down: 100, up: 20, latency: 10, responsiveness: 1_200,
                at: now.addingTimeInterval(-7_200), network: home),
            measurement(
                down: 80, up: 10, latency: 14, responsiveness: 800,
                at: now.addingTimeInterval(-3_600), network: home),
            measurement(
                down: 400, up: nil, latency: 5, responsiveness: nil,
                at: now, network: homeOtherAP),
            measurement(
                down: 50, up: 5, latency: 30, responsiveness: nil,
                at: now, network: office),
        ]
        let groups = SpeedTestHistoryIndex.groups(history)
        XCTAssertEqual(groups.count, 3)
        let homeGroup = groups.first { $0.network.bssid == home.bssid }!
        let summary = SpeedTestHistorySummary(group: homeGroup)

        XCTAssertEqual(summary.network, home)
        XCTAssertEqual(summary.testCount, 2)
        XCTAssertEqual(summary.latest?.downloadMbps ?? -1, 80, accuracy: 0.001)
        XCTAssertEqual(summary.downloadDeltaMbps ?? 0, -20, accuracy: 0.001)
        XCTAssertEqual(summary.uploadDeltaMbps ?? 0, -10, accuracy: 0.001)
        XCTAssertEqual(summary.latencyDeltaMilliseconds ?? 0, 4, accuracy: 0.001)
        XCTAssertEqual(summary.averageDownloadMbps ?? 0, 90, accuracy: 0.001)
        XCTAssertEqual(summary.averageUploadMbps ?? 0, 15, accuracy: 0.001)
        XCTAssertEqual(summary.averageLatencyMilliseconds ?? 0, 12, accuracy: 0.001)
        XCTAssertEqual(summary.grade, "B")
        XCTAssertEqual(summary.latestAt, now.addingTimeInterval(-3_600))
        XCTAssertEqual(summary.previousAt, now.addingTimeInterval(-7_200))
        XCTAssertEqual(summary.periodStart, now.addingTimeInterval(-7_200))
        XCTAssertEqual(summary.periodEnd, now.addingTimeInterval(-3_600))
        XCTAssertTrue(summary.hasPrevious)
        XCTAssertTrue(summary.hasAnyDelta)
    }

    func testSingleResultHasNoFakeZeroForMissingValues() {
        let home = SpeedTestNetwork(ssid: "Home", bssid: "AA:BB:CC:DD:EE:01")
        let at = Date(timeIntervalSince1970: 10_000)
        let group = SpeedTestHistoryIndex.groups([
            measurement(
                down: 100, up: nil, latency: 12, responsiveness: nil, at: at, network: home)
        ]).first!

        XCTAssertEqual(group.testCount, 1)
        let summary = SpeedTestHistorySummary(group: group)
        XCTAssertEqual(summary.latest?.uploadMbps, nil)
        XCTAssertNil(summary.averageUploadMbps)
        XCTAssertNil(summary.downloadDeltaMbps)
        XCTAssertNil(summary.uploadDeltaMbps)
        XCTAssertNil(summary.latencyDeltaMilliseconds)
        XCTAssertFalse(summary.hasPrevious)
        XCTAssertFalse(summary.hasAnyDelta)
        XCTAssertNil(summary.grade)
        XCTAssertEqual(summary.averageDownloadMbps ?? 0, 100, accuracy: 0.001)
        XCTAssertEqual(summary.periodStart, at)
        XCTAssertEqual(summary.periodEnd, at)
    }

    func testScheduleStateSeparatesOffFromNextRun() {
        let next = Date(timeIntervalSince1970: 10_000)
        let off = SpeedTestScheduleState(schedule: .off, nextRun: nil)
        XCTAssertTrue(off.isOff)
        XCTAssertFalse(off.showsNextRun)

        let active = SpeedTestScheduleState(schedule: .hourly, nextRun: next)
        XCTAssertFalse(active.isOff)
        XCTAssertTrue(active.showsNextRun)

        let pending = SpeedTestScheduleState(schedule: .hourly, nextRun: nil)
        XCTAssertFalse(pending.isOff)
        XCTAssertFalse(pending.showsNextRun)
    }
}
