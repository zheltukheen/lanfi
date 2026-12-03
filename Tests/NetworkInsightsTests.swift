import LanFiCore
import XCTest

final class NetworkInsightsTests: XCTestCase {
    private func insight(_ insights: NetworkInsights, _ kind: NetworkInsights.Kind)
        -> NetworkInsights.Insight?
    {
        insights.insights.first { $0.kind == kind }
    }

    private func build(
        _ network: NetworkModel, peers: [NetworkModel] = [], samples: [Int] = []
    ) -> NetworkInsights {
        let all = [network] + peers
        return NetworkInsightBuilder.build(
            network: network,
            metrics: NetworkAnalyzer.analyze(networks: all).metrics(for: network.id),
            utilizationSamples: samples,
            peers: all)
    }

    // MARK: - Security

    func testOpenNetworkIsCritical() {
        let network = makeNetwork(security: "Open")
        let security = insight(build(network), .security)
        XCTAssertEqual(security?.tone, .critical)
        XCTAssertEqual(security?.title, "Open network")
        XCTAssertTrue(security?.detail.contains("not encrypted") == true)
    }

    func testWEPIsCriticalAndLegacyWPAIsAWarning() {
        XCTAssertEqual(insight(build(makeNetwork(security: "WEP")), .security)?.tone, .critical)
        XCTAssertEqual(
            insight(build(makeNetwork(security: "WPA Personal")), .security)?.tone, .warning)
    }

    func testWPSDowngradesASecuredNetworkToAWarning() {
        let network = makeNetwork(security: "WPA2 Personal", wpsEnabled: true)
        let security = insight(build(network), .security)
        XCTAssertEqual(security?.tone, .warning)
        XCTAssertTrue(security?.detail.contains("WPS is enabled") == true)
    }

    func testSecuredNetworkStaysClean() {
        let security = insight(build(makeNetwork(security: "WPA2 Personal")), .security)
        XCTAssertEqual(security?.tone, .good)
        XCTAssertEqual(security?.title, "Secured")
    }

    // MARK: - Signal

    func testSignalToneFollowsTheThresholds() {
        XCTAssertEqual(insight(build(makeNetwork(signal: -55)), .signal)?.tone, .good)
        XCTAssertEqual(insight(build(makeNetwork(signal: -70)), .signal)?.tone, .warning)
        XCTAssertEqual(insight(build(makeNetwork(signal: -80)), .signal)?.tone, .critical)
        XCTAssertEqual(insight(build(makeNetwork(signal: -80)), .signal)?.title, "Weak signal")
    }

    // MARK: - Channel overlap

    func testOverlapNamesTheStrongestNeighbour() {
        let network = makeNetwork(
            id: "mine", bssid: "AA:00:00:00:00:01", ssid: "Mine", channel: 6, signal: -70)
        let strong = makeNetwork(
            id: "strong", bssid: "AA:00:00:00:00:02", ssid: "Neighbour", channel: 6,
            signal: -45)
        let weak = makeNetwork(
            id: "weak", bssid: "AA:00:00:00:00:03", ssid: "Far", channel: 6, signal: -82)
        let overlap = insight(build(network, peers: [strong, weak]), .overlap)
        XCTAssertEqual(overlap?.tone, .critical)
        XCTAssertTrue(overlap?.detail.contains("Neighbour") == true)
        XCTAssertFalse(overlap?.detail.contains("Far") == true)
    }

    func testCleanChannelReportsNoOverlap() {
        let overlap = insight(build(makeNetwork(channel: 1, width: 20)), .overlap)
        XCTAssertEqual(overlap?.tone, .good)
        XCTAssertEqual(overlap?.title, "No channel overlap")
    }

    // MARK: - Busy primary channel

    func testSingleSampleIsNotCalledConsistentlyBusy() {
        let busy = insight(build(makeNetwork(), samples: [90]), .busyPrimary)
        XCTAssertEqual(busy?.tone, .info)
        XCTAssertTrue(busy?.detail.contains("Not enough repeated samples") == true)
    }

    func testRepeatedBusySamplesFlagTheChannel() {
        let busy = insight(build(makeNetwork(), samples: [80, 85, 90, 70, 75]), .busyPrimary)
        XCTAssertEqual(busy?.tone, .warning)
        XCTAssertTrue(busy?.detail.contains("consistently busy") == true)
    }

    func testQuietSamplesAreNotFlagged() {
        let quiet = insight(build(makeNetwork(), samples: [10, 20, 15, 30, 25]), .busyPrimary)
        XCTAssertEqual(quiet?.tone, .good)
        XCTAssertTrue(quiet?.detail.contains("Median utilization 20%") == true)
    }

    func testNetworkWithoutBSSLoadSaysItCannotJudge() {
        let unknown = insight(build(makeNetwork(utilization: nil)), .busyPrimary)
        XCTAssertEqual(unknown?.tone, .info)
        XCTAssertTrue(unknown?.detail.contains("BSS Load") == true)
    }

    // MARK: - Wi-Fi 7 multi-link

    private func multiLinkElement(links: [Int: String]) -> InformationElement {
        var lines = ["AP MLD address: AA:BB:CC:DD:EE:FF"]
        for (id, bssid) in links.sorted(by: { $0.key < $1.key }) {
            lines.append("Link \(id) BSSID: \(bssid)")
        }
        return InformationElement(
            id: "ml", elementId: 255, length: 10, name: "Extension: Multi-Link",
            summary: "Multi-Link · Basic", detailLines: lines, rawHex: "ff")
    }

    func testMultiLinkCardCountsAdvertisedLinksAndBSSIDs() {
        let network = makeNetwork(
            width: 320, generation: .mode11be,
            informationElements: [multiLinkElement(links: [0: "AA:00:00:00:00:01"])])
        let multiLink = insight(build(network), .multiLink)
        XCTAssertEqual(multiLink?.tone, .good)
        XCTAssertTrue(multiLink?.detail.contains("Links advertised: 1") == true)
        XCTAssertTrue(multiLink?.detail.contains("Links with a BSSID: 1") == true)
        XCTAssertTrue(multiLink?.detail.contains("320 MHz supported") == true)
        XCTAssertTrue(multiLink?.detail.contains("AA:BB:CC:DD:EE:FF") == true)
    }

    func testEHTWithoutMultiLinkElementExplainsTheAppleLimit() {
        let network = makeNetwork(generation: .mode11be)
        let multiLink = insight(build(network), .multiLink)
        XCTAssertEqual(multiLink?.tone, .info)
        XCTAssertTrue(multiLink?.detail.contains("macOS scan results omit") == true)
    }

    func testNonWiFi7NetworkHasNoMultiLinkCard() {
        let network = makeNetwork(generation: .mode11ax)
        XCTAssertNil(insight(build(network), .multiLink))
    }

    func testAttentionCountCountsWarningsAndCriticalOnly() {
        let insights = build(makeNetwork(security: "Open", signal: -80))
        XCTAssertEqual(insights.attentionCount, 2)
    }
}
