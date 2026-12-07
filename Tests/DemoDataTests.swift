import XCTest

/// The documentation screenshots must never show the reviewer's own networks:
/// the demo neighbourhood is generated, synthetic, and reproducible per seed.
final class DemoDataTests: XCTestCase {
    func testNeighbourhoodIsReproducibleForTheSameSeed() {
        let first = DemoData.networks(seed: 42)
        let second = DemoData.networks(seed: 42)

        XCTAssertEqual(first.map(\.bssid), second.map(\.bssid))
        XCTAssertEqual(first.map(\.ssid), second.map(\.ssid))
        XCTAssertEqual(first.map(\.signal), second.map(\.signal))
        XCTAssertEqual(first.map(\.channelUtilization), second.map(\.channelUtilization))
    }

    func testDifferentSeedsProduceDifferentIdentifiers() {
        let first = DemoData.networks(seed: 1).map(\.bssid)
        let second = DemoData.networks(seed: 2).map(\.bssid)

        XCTAssertNotEqual(first, second)
    }

    func testGeneratedNetworksAreDistinctAndCoverEveryBand() {
        let networks = DemoData.networks()

        XCTAssertGreaterThanOrEqual(networks.count, 12)
        XCTAssertEqual(Set(networks.map(\.bssid)).count, networks.count)
        XCTAssertEqual(Set(networks.map(\.band)), [.band24, .band5, .band6])
        XCTAssertTrue(networks.allSatisfy { !$0.ssid.isEmpty })
    }

    func testBssidsAreWellFormedHardwareAddresses() {
        let pattern = "^([0-9A-F]{2}:){5}[0-9A-F]{2}$"
        for network in DemoData.networks() {
            XCTAssertNotNil(
                network.bssid.range(of: pattern, options: .regularExpression),
                "Malformed BSSID: \(network.bssid)")
        }
    }

    func testConnectedNetworkIsTheStrongestFiveGigahertzRadio() {
        let networks = DemoData.networks()
        let connected = DemoData.connectedNetwork(in: networks)

        XCTAssertEqual(connected?.band, .band5)
        XCTAssertEqual(connected?.signal, networks.filter { $0.band == .band5 }.map(\.signal).max())
    }

    func testFixtureNamesAreInvented() {
        let names = Set(DemoData.networks().map(\.ssid))
        let realWorldNames = [
            "AX55", "LanFi-Office", "Studio-Guest", "Ctylink-114", "RT-GPON-1ABF",
            "TP-Link_A15F", "Neighbor-DFS", "Lab-6E", "Sensor-IoT",
        ]

        XCTAssertTrue(realWorldNames.allSatisfy { !names.contains($0) })
    }
}
