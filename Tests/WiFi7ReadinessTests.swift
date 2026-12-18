import XCTest
import LanFiCore

final class WiFi7ReadinessTests: XCTestCase {
    private func rnrElement() -> InformationElement {
        let hex = "00 0D 85 25 00 AA BB CC DD EE FF 04 03 02 01 10 FF"
        return InformationElement(
            id: "201-1", elementId: 201, length: 17, name: "Reduced Neighbor Report",
            summary: "1 neighbour · 1 on 6 GHz", detailLines: [], rawHex: hex)
    }

    private func multiLinkElement(apMLD: String, details: [String]) -> InformationElement {
        InformationElement(
            id: "ml-\(apMLD)-\(details.count)", elementId: 255, length: 10,
            name: "Extension: Multi-Link", summary: "Multi-Link · Basic",
            detailLines: ["AP MLD address: \(apMLD)"] + details, rawHex: "")
    }

    func testEmptyScanSaysNothingWasAdvertised() {
        let report = WiFi7ReadinessAudit.report(networks: [makeNetwork()])

        XCTAssertTrue(report.isEmpty)
        XCTAssertEqual(report.findings.map(\.kind), [.none])
    }

    func testAdvertisedSixGHzNeighbourNotInScanIsCountedAsUnseen() {
        let reporter = makeNetwork(
            bssid: "11:22:33:44:55:66", ssid: "Home", band: .band5, channel: 36,
            informationElements: [rnrElement()])

        let report = WiFi7ReadinessAudit.report(networks: [reporter])

        XCTAssertEqual(report.sixGHzAdvertised, 1)
        XCTAssertEqual(report.sixGHzUnseen, 1)
        XCTAssertFalse(report.isEmpty)
        XCTAssertTrue(report.findings.map(\.kind).contains(.unseenSixGHz))
    }

    func testVisibleSixGHzAndAdvertisedNeighbourAreCountedApart() {
        let reporter = makeNetwork(
            bssid: "11:22:33:44:55:66", ssid: "Home", band: .band5, channel: 36,
            informationElements: [rnrElement()])
        let neighbour = makeNetwork(
            bssid: "AA:BB:CC:DD:EE:FF", ssid: "Home", band: .band6, channel: 37)

        let report = WiFi7ReadinessAudit.report(networks: [reporter, neighbour])

        XCTAssertEqual(report.sixGHzAdvertised, 1)
        XCTAssertEqual(report.sixGHzUnseen, 0)
        XCTAssertEqual(report.sixGHzVisible, 1)
        XCTAssertTrue(report.findings.map(\.kind).contains(.visibleSixGHz))
    }

    func testMultiLinkGroupCountsAdvertisedAndVisibleLinks() {
        let mld = "BB:BB:BB:BB:BB:00"
        let only = makeNetwork(
            bssid: "BB:BB:BB:BB:BB:01", ssid: "Office",
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 2 BSSID: BB:BB:BB:BB:BB:03"])
            ])

        let report = WiFi7ReadinessAudit.report(networks: [only])

        XCTAssertEqual(report.multiLinkGroups, 1)
        XCTAssertEqual(report.advertisedLinks, 2)
        XCTAssertEqual(report.visibleLinks, 1)
        XCTAssertTrue(report.findings.map(\.kind).contains(.multiLink))
    }

    func testWiFi7GenerationAnd320AdvertAreCounted() {
        let wide = makeNetwork(
            bssid: "CC:CC:CC:CC:CC:01", ssid: "Lab", band: .band6, channel: 37,
            width: 160, generation: .mode11be,
            informationElements: [
                InformationElement(
                    id: "eht-320", elementId: 255, length: 4, name: "Extension: EHT",
                    summary: "EHT Operation · 320 MHz", detailLines: [], rawHex: "")
            ])

        let report = WiFi7ReadinessAudit.report(networks: [wide])

        XCTAssertEqual(report.wiFi7Radios, 1)
        XCTAssertEqual(report.wide320Advertised, 1)
        XCTAssertTrue(report.findings.map(\.kind).contains(.wide320))
    }
}
