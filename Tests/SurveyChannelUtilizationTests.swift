import XCTest

final class SurveyChannelUtilizationTests: XCTestCase {
    func testSameChannelNumberOnAnotherBandDoesNotAddLoad() {
        let serving = makeNetwork(band: .band24, channel: 1)
        let other = makeNetwork(bssid: "AA:00:00:00:00:02", band: .band6, channel: 1, signal: -40)
        let neighbors = SurveyChannelUtilization.neighbors(for: serving, in: [serving, other])
        XCTAssertEqual(SurveyChannelUtilization.percent(channel: 1, neighbors: neighbors), 0)
    }

    func testUnknownChannelRecordsNothing() {
        XCTAssertNil(
            SurveyChannelUtilization.percent(
                channel: 0, neighbors: [SurveyChannelNeighbor(channel: 36, rssi: -40)]))
    }

    func testCleanChannelRecordsZero() {
        XCTAssertEqual(
            SurveyChannelUtilization.percent(
                channel: 36, neighbors: [SurveyChannelNeighbor(channel: 44, rssi: -40)]), 0)
        XCTAssertEqual(SurveyChannelUtilization.percent(channel: 36, neighbors: []), 0)
    }

    func testShareFallsToZeroAtTheThreshold() {
        XCTAssertEqual(SurveyChannelUtilization.share(for: -70), 25, accuracy: 0.001)
        XCTAssertEqual(SurveyChannelUtilization.share(for: -76), 12.5, accuracy: 0.001)
        XCTAssertEqual(
            SurveyChannelUtilization.share(for: SurveyChannelUtilization.thresholdDbm), 0,
            accuracy: 0.001)
        XCTAssertEqual(SurveyChannelUtilization.share(for: -95), 0, accuracy: 0.001)
    }

    func testFourCleanNeighboursFillTheChannel() {
        let neighbors = (0..<4).map { _ in SurveyChannelNeighbor(channel: 36, rssi: -65) }
        XCTAssertEqual(SurveyChannelUtilization.percent(channel: 36, neighbors: neighbors), 100)
        let five = neighbors + [SurveyChannelNeighbor(channel: 36, rssi: -60)]
        XCTAssertEqual(
            SurveyChannelUtilization.percent(channel: 36, neighbors: five), 100,
            "the load is capped at 100 %")
    }

    func testOnlyTheServingChannelCounts() {
        let neighbors = [
            SurveyChannelNeighbor(channel: 36, rssi: -60),
            SurveyChannelNeighbor(channel: 44, rssi: -40),
            SurveyChannelNeighbor(channel: 44, rssi: -40),
        ]
        XCTAssertEqual(SurveyChannelUtilization.percent(channel: 36, neighbors: neighbors), 25)
    }

    func testStoredLoadSurvivesTheCSV() throws {
        var sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -60, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000), channel: 36)
        sample.channelUtilization = 45
        let csv = SurveyCSVExport.csv(samples: [sample])
        XCTAssertTrue(csv.split(separator: "\n")[0].contains("channelUtilization"))
        let imported = try SurveyCSVImport.parse(csv)
        XCTAssertEqual(imported.first?.channelUtilization, 45)
    }

    func testChannelReportAveragesTheLoad() throws {
        var first = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -55, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(), band: .band5, channel: 36)
        first.channelUtilization = 40
        var second = SurveySample(
            id: UUID(), x: 0.6, y: 0.5, rssi: -65, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(), band: .band5, channel: 36)
        second.channelUtilization = 20
        var project = SurveyProject.new(name: "HQ")
        project.samples = [first, second]
        let summary = try XCTUnwrap(SurveyChannelReport.summaries(project: project).first)
        XCTAssertEqual(summary.averageUtilization, 30)
        XCTAssertEqual(summary.detail.contains("30%"), true)
    }
}
