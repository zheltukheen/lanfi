import XCTest
import LanFiCore

final class ChannelAdvisorTests: XCTestCase {
    override func setUpWithError() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/regulatory-db.txt")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("regulatory-db.txt is not in the source tree")
        }
        RegulatoryDatabase.database = RegulatoryDatabase.load(from: url)
    }

    func testAvoidsDFSWhenCurrentChannelIsNotDFS() throws {
        let connected = makeNetwork(
            id: "connected", band: .band5, channel: 36, generation: .mode11ac,
            signal: -50,
            informationElements: [
                InformationElement(
                    id: "wps", elementId: 221, length: 20,
                    name: "Vendor Specific", summary: "WPS",
                    detailLines: ["Model: Archer AX55"], rawHex: ""
                )
            ]
        )
        let interferer = makeNetwork(id: "other", band: .band5, channel: 36, generation: .mode11ac, signal: -40)
        let report = NetworkAnalyzer.analyze(networks: [connected, interferer])
        let advice = try XCTUnwrap(
            ChannelAdvisor.advice(for: connected, report: report, allNetworks: [connected, interferer])
        )
        if let recommended = advice.recommendation {
            XCTAssertFalse(recommended.isDFS)
            XCTAssertEqual(recommended.band, .band5)
        }
        XCTAssertEqual(advice.routerModel, "Archer AX55")
    }

    func testWiFi4DoesNotGet6GHz() throws {
        let connected = makeNetwork(id: "n", band: .band6, channel: 37, generation: .mode11n, signal: -50)
        let report = NetworkAnalyzer.analyze(networks: [connected])
        XCTAssertNil(ChannelAdvisor.advice(for: connected, report: report, allNetworks: [connected]))
    }

    func testRussiaAdviceNeverSuggestsProhibitedChannels() throws {
        let connected = makeNetwork(
            id: "connected", band: .band5, channel: 36, generation: .mode11ac,
            signal: -50, countryCode: "RU")
        let interferer = makeNetwork(
            id: "other", band: .band5, channel: 36, generation: .mode11ac,
            signal: -30, countryCode: "RU")
        let report = NetworkAnalyzer.analyze(networks: [connected, interferer])
        let advice = try XCTUnwrap(
            ChannelAdvisor.advice(for: connected, report: report, allNetworks: [connected, interferer]))
        if let recommended = advice.recommendation {
            XCTAssertFalse((100...128).contains(recommended.channel))
            XCTAssertEqual(recommended.band, .band5)
        } else {
            XCTAssertFalse(advice.shouldChange)
        }
    }
}
