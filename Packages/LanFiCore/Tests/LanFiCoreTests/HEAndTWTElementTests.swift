import XCTest
import LanFiCore

final class HEOperationInfoTests: XCTestCase {

    func testPartialColorIsNotDisabled() {
        // Parameters byte 0 = TWT Required. Color octet 0x45 = color 5, partial.
        let info = HEOperationInfo.parse(elementRawHex: "24 08 00 00 45 00 00")
        XCTAssertEqual(info?.bssColor, 5)
        XCTAssertEqual(info?.partialBSSColor, true)
        XCTAssertEqual(info?.bssColorDisabled, false)
        XCTAssertEqual(info?.usableColor, 5)
        XCTAssertEqual(info?.twtRequired, true)
    }

    func testDisabledColorIsNotUsable() {
        let info = HEOperationInfo.parse(elementRawHex: "24 00 00 00 85 00 00")
        XCTAssertEqual(info?.bssColor, 5)
        XCTAssertEqual(info?.partialBSSColor, false)
        XCTAssertEqual(info?.bssColorDisabled, true)
        XCTAssertNil(info?.usableColor)
    }

    func testColorZeroIsNotAUsableColor() {
        let info = HEOperationInfo.parse(elementRawHex: "24 00 00 00 00 00 00")
        XCTAssertNil(info?.usableColor)
    }

    func testSixGHzInformationBitIsSeventeen() {
        let info = HEOperationInfo.parse(elementRawHex: "24 00 00 02 05 00 00 25 00 2F 2F 00")
        XCTAssertEqual(info?.sixGHzOperationInfoPresent, true)
    }
}

final class TWTScheduleTests: XCTestCase {

    private func element(_ id: Int, _ name: String, _ hex: String) -> InformationElement {
        InformationElement(
            id: "\(id)-1", elementId: id, length: hex.count / 3, name: name,
            summary: name, detailLines: [], rawHex: hex)
    }

    func testBroadcastSchedulesAreReadWithIntervalAndDuration() {
        // Control 0x08 = broadcast. Set 1: accept, exponent 10, mantissa 976,
        // duration 4 x 256 µs, ID 1, persistence 255.
        // Set 2: last set, recommendation 4 (R-TWT), duration 1 x 256 µs.
        let twt = element(
            216, "TWT",
            "08 08 28 00 00 04 D0 03 08 FF 28 2A 00 00 01 E8 03 10 0A")
        let schedule = TWTSchedule.parse(elements: [twt])

        XCTAssertEqual(schedule?.broadcastSchedules.count, 2)
        let first = schedule?.broadcastSchedules.first
        XCTAssertEqual(first?.id, 1)
        XCTAssertEqual(first?.wakeIntervalMicroseconds, 976 << 10)
        XCTAssertEqual(first?.minimumWakeDurationMicroseconds, 4 * 256)
        XCTAssertEqual(first?.persistsIndefinitely, true)
        XCTAssertEqual(schedule?.broadcastSchedules.last?.isRestricted, true)
        XCTAssertEqual(schedule?.broadcastSchedules.last?.id, 2)
        XCTAssertEqual(schedule?.broadcastSchedules.last?.persistenceBeaconIntervals, 11)
    }

    func testIndividualElementIsNotABroadcastSchedule() {
        let twt = element(216, "TWT", "00 08 28 00 00 00 00 04 D0 03 00")
        let schedule = TWTSchedule.parse(elements: [twt])
        XCTAssertEqual(schedule?.individualOnly, true)
        XCTAssertTrue(schedule?.broadcastSchedules.isEmpty == true)
    }

    func testTWTRequiredComesFromHEOperation() {
        let he = element(255, "Extension: HE Operation", "24 08 00 00 05 00 00")
        let schedule = TWTSchedule.parse(elements: [he])
        XCTAssertEqual(schedule?.requiresTWT, true)
        XCTAssertTrue(schedule?.broadcastSchedules.isEmpty == true)
    }

    func testNoTWTElementsMeansNoSchedule() {
        XCTAssertNil(TWTSchedule.parse(elements: []))
    }
}

final class CorrectedExtensionIDTests: XCTestCase {

    private func parse(_ payload: [UInt8]) -> InformationElement? {
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        return InformationElementParser.parse(data).elements.first
    }

    func testSpatialReuseIsExtensionThirtyNine() throws {
        let element = try XCTUnwrap(parse([39, 0x0F]))
        XCTAssertEqual(element.name, "Extension: Spatial Reuse Parameter Set")
        XCTAssertTrue(element.summary.contains("SRG Information present"))
    }

    func testExtensionFiftyFiveIsMultipleBSSIDConfiguration() throws {
        let element = try XCTUnwrap(parse([55, 0x01, 0x02]))
        XCTAssertEqual(element.name, "Extension: Multiple BSSID Configuration")
    }

    func testBssColorChangeAnnouncementIsDecoded() throws {
        let element = try XCTUnwrap(parse([42, 2, 5]))
        XCTAssertEqual(element.name, "Extension: BSS Color Change Announcement")
        XCTAssertTrue(element.summary.contains("New color 5"))
        XCTAssertTrue(element.detailLines.contains("BSS Color Change: countdown 2 TBTTs"))
    }
}
