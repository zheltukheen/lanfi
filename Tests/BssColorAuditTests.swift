import XCTest
import LanFiCore

final class BssColorAuditTests: XCTestCase {

    private func heElement(colorHex: UInt8, twtRequired: Bool = false) -> InformationElement {
        // Element 255, extension 36, three parameter octets, colour octet.
        let params: [UInt8] = [36, twtRequired ? 0x08 : 0x00, 0x00, 0x00, colorHex, 0x00, 0x00]
        let hex = params.map { String(format: "%02X", $0) }.joined(separator: " ")
        return InformationElement(
            id: "255-1", elementId: 255, length: params.count, name: "Extension: HE Operation",
            summary: "BSS Color", detailLines: [], rawHex: hex)
    }

    func testSameColorOnOneChannelIsReportedOnce() {
        let networks = [
            makeNetwork(
                id: "a", bssid: "AA:BB:CC:00:00:01", ssid: "One", band: .band5, channel: 36,
                informationElements: [heElement(colorHex: 5)]),
            makeNetwork(
                id: "b", bssid: "AA:BB:CC:00:00:02", ssid: "Two", band: .band5, channel: 36,
                informationElements: [heElement(colorHex: 5)]),
        ]

        let findings = BssColorAudit.findings(in: networks)
        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.kind, BssColorFinding.Kind.sameColor)
        XCTAssertEqual(findings.first?.color, 5)
        XCTAssertEqual(findings.first?.bssids.count, 2)
    }

    func testSameColorOnDifferentChannelsIsNotReported() {
        let networks = [
            makeNetwork(
                id: "a", bssid: "AA:BB:CC:00:00:01", band: .band5, channel: 36,
                informationElements: [heElement(colorHex: 5)]),
            makeNetwork(
                id: "b", bssid: "AA:BB:CC:00:00:02", band: .band5, channel: 149,
                informationElements: [heElement(colorHex: 5)]),
        ]
        XCTAssertTrue(BssColorAudit.findings(in: networks).isEmpty)
    }

    func testColorZeroIsNotACollision() {
        let networks = [
            makeNetwork(
                id: "a", bssid: "AA:BB:CC:00:00:01", band: .band5, channel: 36,
                informationElements: [heElement(colorHex: 0)]),
            makeNetwork(
                id: "b", bssid: "AA:BB:CC:00:00:02", band: .band5, channel: 36,
                informationElements: [heElement(colorHex: 0)]),
        ]
        XCTAssertTrue(BssColorAudit.findings(in: networks).isEmpty)
    }

    func testDisabledColoringIsReportedAsAState() {
        let network = makeNetwork(
            id: "off", bssid: "AA:BB:CC:00:00:03", band: .band24, channel: 6,
            informationElements: [heElement(colorHex: 0x85)])
        let findings = BssColorAudit.findings(in: [network])
        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.kind, BssColorFinding.Kind.coloringDisabled)
    }

    func testNetworksWithoutHEOperationStayQuiet() {
        let network = makeNetwork(id: "plain", band: .band24, channel: 6)
        XCTAssertTrue(BssColorAudit.findings(in: [network]).isEmpty)
    }
}
