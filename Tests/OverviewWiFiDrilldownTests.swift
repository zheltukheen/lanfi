import XCTest

@testable import LanFi

final class OverviewWiFiDrilldownTests: XCTestCase {
    private func network(id: String, band: WiFiBand, channel: Int, signal: Int) -> NetworkModel {
        makeNetwork(
            id: id, bssid: "AA:BB:CC:DD:EE:\(id)", ssid: "Net \(id)",
            band: band, channel: channel, signal: signal)
    }

    func testCountsAndBandsUseTheFullSet() {
        let drilldown = OverviewWiFiDrilldown(
            networks: [
                network(id: "01", band: .band24, channel: 6, signal: -50),
                network(id: "02", band: .band5, channel: 36, signal: -60),
                network(id: "03", band: .band5, channel: 36, signal: -70),
            ],
            selectedBand: nil, selectedChannel: nil)

        XCTAssertEqual(drilldown.countsByBand[.band24], 1)
        XCTAssertEqual(drilldown.countsByBand[.band5], 2)
        XCTAssertNil(drilldown.countsByBand[.band6])
        XCTAssertEqual(drilldown.availableBands, [.band24, .band5])
        XCTAssertEqual(drilldown.rows.count, 3)
        XCTAssertFalse(drilldown.hasFilter)
    }

    func testBandFilterAndStaleBandFallback() {
        let networks = [
            network(id: "01", band: .band24, channel: 6, signal: -50),
            network(id: "02", band: .band5, channel: 36, signal: -60),
        ]
        let filtered = OverviewWiFiDrilldown(
            networks: networks, selectedBand: .band5, selectedChannel: nil)
        XCTAssertEqual(filtered.effectiveBand, .band5)
        XCTAssertEqual(filtered.visibleNetworks.map(\.id), ["02"])
        XCTAssertTrue(filtered.hasFilter)

        let stale = OverviewWiFiDrilldown(
            networks: networks, selectedBand: .band6, selectedChannel: nil)
        XCTAssertNil(stale.effectiveBand)
        XCTAssertEqual(stale.visibleNetworks.count, 2)
        XCTAssertFalse(stale.hasFilter)
    }

    func testChannelFilterKeepsSignalOrderAndDropsMissingChannel() {
        let networks = [
            network(id: "01", band: .band5, channel: 36, signal: -70),
            network(id: "02", band: .band5, channel: 36, signal: -50),
            network(id: "03", band: .band5, channel: 44, signal: -60),
        ]
        let channel36 = SupportedChannel(band: .band5, channel: 36)
        let filtered = OverviewWiFiDrilldown(
            networks: networks, selectedBand: .band5, selectedChannel: channel36)

        XCTAssertEqual(filtered.effectiveChannel, channel36)
        XCTAssertEqual(filtered.rows.map(\.id), ["02", "01"])
        XCTAssertEqual(filtered.groups[channel36]?.count, 2)

        let missing = SupportedChannel(band: .band5, channel: 149)
        let stale = OverviewWiFiDrilldown(
            networks: networks, selectedBand: .band5, selectedChannel: missing)
        XCTAssertNil(stale.effectiveChannel)
        XCTAssertEqual(stale.rows.map(\.id), ["02", "03", "01"])
    }

    func testEqualSignalsSortByID() {
        let drilldown = OverviewWiFiDrilldown(
            networks: [
                network(id: "b", band: .band24, channel: 1, signal: -55),
                network(id: "a", band: .band24, channel: 1, signal: -55),
            ],
            selectedBand: nil, selectedChannel: nil)
        XCTAssertEqual(drilldown.rows.map(\.id), ["a", "b"])
    }

    func testLinkRateSeparatesMissingAndZeroFromAValue() {
        XCTAssertEqual(OverviewLinkRate.text(maxRate: nil), "—")
        XCTAssertEqual(OverviewLinkRate.text(maxRate: 0), "—")
        XCTAssertEqual(OverviewLinkRate.text(maxRate: 866.4), "866 Mbit/s")
    }
}
