import XCTest
import LanFiCore

final class ChannelWidthAuditTests: XCTestCase {

    private func element(id: Int, name: String, hex: String) -> InformationElement {
        InformationElement(
            id: "\(id)-1", elementId: id, length: 8, name: name, summary: name,
            detailLines: [], rawHex: hex)
    }

    private var ht40: InformationElement {
        // HT Operation: primary 6, HT info 0x05 = width bit set, secondary above.
        element(id: 61, name: "HT Operation", hex: "06 05 00")
    }

    private var vhtUseHT: InformationElement {
        // VHT Operation width 0 means "use the HT width".
        element(id: 192, name: "VHT Operation", hex: "00 2A 00")
    }

    func testVHTWidthZeroInheritsHTWidth() {
        let audit = ChannelWidthAudit.inspect(elements: [ht40, vhtUseHT], band: .band5)
        XCTAssertEqual(audit.htWidthMHz, 40)
        XCTAssertEqual(audit.effectiveMHz, 40)
        XCTAssertEqual(audit.source, .ht)
        XCTAssertTrue(audit.defects.isEmpty)
    }

    func testVHTWidthZeroWithoutHTIsADefect() {
        let audit = ChannelWidthAudit.inspect(elements: [vhtUseHT], band: .band5)
        XCTAssertNil(audit.effectiveMHz)
        XCTAssertTrue(audit.defects.contains(.vhtWithoutHT))
    }

    func testHTWidthBitWithoutSecondaryChannelIsADefect() {
        // Width bit set, secondary offset 0: 40 MHz is not defined.
        let broken = element(id: 61, name: "HT Operation", hex: "06 04 00")
        let audit = ChannelWidthAudit.inspect(elements: [broken], band: .band24)
        XCTAssertTrue(audit.defects.contains(.htWidthWithoutSecondary))
        XCTAssertEqual(audit.htWidthMHz, 20)
    }

    func testVHTWiderThanTwentyNeedsTheHTWidthBit() {
        let vht80 = element(id: 192, name: "VHT Operation", hex: "01 2A 00")
        let ht20 = element(id: 61, name: "HT Operation", hex: "06 00 00")
        let audit = ChannelWidthAudit.inspect(elements: [vht80, ht20], band: .band5)
        XCTAssertTrue(audit.defects.contains(.vhtWiderThanHT))
    }

    func testSixGHzEHTWidthWinsOverHE() {
        // HE Operation: 6 GHz info present (bit 17), 80 MHz.
        let he = element(
            id: 255, name: "Extension: HE Operation",
            hex: "24 00 00 02 05 00 00 25 02 2F 2F 00")
        // EHT Operation: 320 MHz, center segments 47 and 31.
        let eht = element(
            id: 255, name: "Extension: EHT Operation",
            hex: "6A 01 00 00 00 00 04 2F 1F")

        let audit = ChannelWidthAudit.inspect(elements: [he, eht], band: .band6)
        XCTAssertEqual(audit.heSixGHzWidthMHz, 80)
        XCTAssertEqual(audit.ehtWidthMHz, 320)
        XCTAssertEqual(audit.effectiveMHz, 320)
        XCTAssertEqual(audit.source, .eht)
        XCTAssertTrue(audit.defects.isEmpty)
    }

    func test320WithoutSecondCenterSegmentIsADefect() {
        let eht = element(
            id: 255, name: "Extension: EHT Operation",
            hex: "6A 01 00 00 00 00 04 2F 00")
        let audit = ChannelWidthAudit.inspect(elements: [eht], band: .band6)
        XCTAssertTrue(audit.defects.contains(.eht320WithoutSecondSegment))
    }

    func test320OutsideSixGHzIsADefect() {
        let eht = element(
            id: 255, name: "Extension: EHT Operation",
            hex: "6A 01 00 00 00 00 04 2F 1F")
        let audit = ChannelWidthAudit.inspect(elements: [eht], band: .band5)
        XCTAssertTrue(audit.defects.contains(.eht320Outside6GHz))
    }

    func testHTElementOnSixGHzIsADefect() {
        let audit = ChannelWidthAudit.inspect(elements: [ht40], band: .band6)
        XCTAssertTrue(audit.defects.contains(.htOrVHTOnSixGHz))
    }

    func testEightyPlusEightyStaysTwoSegments() {
        let vht8080 = element(id: 192, name: "VHT Operation", hex: "03 2A 9C")
        let audit = ChannelWidthAudit.inspect(elements: [ht40, vht8080], band: .band5)
        XCTAssertTrue(audit.eightPlusEight)
        XCTAssertNil(audit.vhtWidthMHz)
        XCTAssertNil(audit.effectiveMHz)
        XCTAssertEqual(audit.source, .vht)
    }

    func testLegacyBeaconWithoutHTOperationIsTwentyMHz() {
        let audit = ChannelWidthAudit.inspect(elements: [], band: .band24)
        XCTAssertEqual(audit.effectiveMHz, 20)
        XCTAssertEqual(audit.source, .legacy)
    }

    func testEmptySixGHzBeaconStaysUnknown() {
        let audit = ChannelWidthAudit.inspect(elements: [], band: .band6)
        XCTAssertNil(audit.effectiveMHz)
        XCTAssertNil(audit.source)
    }

    func testReservedEHTWidthIsADefect() {
        let eht = element(
            id: 255, name: "Extension: EHT Operation",
            hex: "6A 01 00 00 00 00 07 2F 1F")
        let audit = ChannelWidthAudit.inspect(elements: [eht], band: .band6)
        XCTAssertTrue(audit.defects.contains(.ehtReservedWidth))
        XCTAssertNil(audit.ehtWidthMHz)
    }
}
