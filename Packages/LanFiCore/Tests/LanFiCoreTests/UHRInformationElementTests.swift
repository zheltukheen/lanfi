import XCTest

@testable import LanFiCore

final class UHRInformationElementTests: XCTestCase {
    private func element(_ payload: [UInt8]) -> InformationElement? {
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        return InformationElementParser.parse(data).elements.first
    }

    func testUHRCapabilitiesDecodeNPCAAndDBE() throws {
        // Ext 152: MAC capabilities 6 bytes (NPCA bit 3, DBE bit 9,
        // Co-BF bit 5 and Co-SR bit 6 of the fifth byte), then 5 PHY bytes.
        let payload: [UInt8] = [152, 0x08, 0x02, 0x00, 0x00, 0x60, 0x00, 0, 0, 0, 0, 0]
        let element = try XCTUnwrap(element(payload))
        XCTAssertEqual(element.name, "Extension: UHR Capabilities")
        XCTAssertTrue(element.summary.contains("D2.0 draft"))
        XCTAssertTrue(element.summary.contains("NPCA"))
        XCTAssertTrue(element.detailLines.contains("NPCA: supported"))
        XCTAssertTrue(element.detailLines.contains("DBE: supported"))
        XCTAssertTrue(element.detailLines.contains("Co-BF: supported"))
        XCTAssertTrue(element.detailLines.contains("Co-SR: supported"))
        XCTAssertTrue(element.detailLines.contains { $0.hasPrefix("Raw: ") })
    }

    func testUHRCapabilitiesWithoutFeatureBitsStaysQuiet() throws {
        let payload: [UInt8] = [152, 0x00, 0x00]
        let element = try XCTUnwrap(element(payload))
        XCTAssertTrue(element.summary.contains("UHR Capabilities"))
        XCTAssertFalse(element.summary.contains("NPCA"))
        XCTAssertTrue(element.detailLines.contains("NPCA: not supported"))
    }

    func testUHROperationKeepsRawBytesInsteadOfGuessingSubfields() throws {
        let payload: [UInt8] = [151, 0x01, 0x02, 0x03]
        let element = try XCTUnwrap(element(payload))
        XCTAssertEqual(element.name, "Extension: UHR Operation")
        XCTAssertTrue(element.summary.contains("D2.0 draft"))
        XCTAssertTrue(element.detailLines.contains("Raw: 01 02 03"))
        XCTAssertTrue(
            element.detailLines.contains { $0.contains("instead of guessing their order") })
    }

    func testMAPCElementReportsAPIDAndCapabilities() throws {
        // control = AP ID present, common length 5, capabilities 0x0007.
        let payload: [UInt8] = [153, 0x01, 0x05, 0x07, 0x00]
        let element = try XCTUnwrap(element(payload))
        XCTAssertEqual(element.name, "Extension: MAPC")
        XCTAssertTrue(element.detailLines.contains("AP ID present: yes"))
        XCTAssertTrue(element.detailLines.contains("MAPC capabilities bitmap: 0x0007"))
    }

    func testSMDElementIsNamedAsASeamlessMobilityDomain() throws {
        let element = try XCTUnwrap(element([154, 0xAA, 0xBB]))
        XCTAssertEqual(element.name, "Extension: SMD")
        XCTAssertTrue(element.summary.contains("Seamless Mobility Domain"))
        XCTAssertTrue(element.summary.contains("D2.0 draft"))
    }

    func testEveryRemainingUHRElementKeepsABrowsableRawPayload() throws {
        let expected: [UInt8: String] = [
            155: "Extension: BSS SMD Transition Parameters",
            156: "Extension: Channel Usage",
            157: "Extension: UHR Mode Change",
            158: "Extension: UHR Parameter Update",
            159: "Extension: TXPI",
        ]
        for (extId, name) in expected {
            let element = try XCTUnwrap(element([extId, 0x11, 0x22]))
            XCTAssertEqual(element.name, name)
            XCTAssertTrue(element.detailLines.contains("Raw: 11 22"), name)
        }
    }
}
