import XCTest
import LanFiCore

final class InformationElementAuditTests: XCTestCase {
    private func element(_ id: Int, name: String, raw: String = "00") -> InformationElement {
        InformationElement(
            id: "\(id)-\(UUID().uuidString)", elementId: id, length: 1, name: name,
            summary: "", detailLines: [], rawHex: raw)
    }

    func testEmptyListHasNoGap() {
        let summary = InformationElementAudit.summary(for: [])
        XCTAssertEqual(summary.total, 0)
        XCTAssertFalse(summary.hasGap)
        XCTAssertNil(summary.detailText)
    }

    func testUnknownElementIsACoverageGapNotADefect() {
        let elements = [
            element(0, name: "SSID", raw: "41"),
            element(191, name: "VHT Capabilities"),
            element(250, name: "Element 250", raw: "ABCD"),
        ]
        let summary = InformationElementAudit.summary(for: elements)
        XCTAssertEqual(summary.total, 3)
        XCTAssertEqual(summary.decoded, 2)
        XCTAssertEqual(summary.unknownIds, [250])
        XCTAssertTrue(summary.hasGap)
        XCTAssertFalse(summary.hasDefect)
        XCTAssertTrue(summary.valueText.contains("2"))
    }

    func testRepeatedVendorElementsAreNormal() {
        let elements = [
            element(221, name: "Vendor Specific", raw: "0050F204"),
            element(221, name: "Vendor Specific: Microsoft", raw: "0050F201"),
        ]
        let summary = InformationElementAudit.summary(for: elements)
        XCTAssertEqual(summary.vendorSpecificCount, 2)
        XCTAssertFalse(summary.hasDefect)
    }

    func testTwoDifferentSSIDsAreAConflict() {
        let elements = [
            element(0, name: "SSID", raw: "41"),
            element(0, name: "SSID", raw: "42"),
        ]
        let summary = InformationElementAudit.summary(for: elements)
        XCTAssertEqual(summary.conflictingIds, [0])
        XCTAssertTrue(summary.hasDefect)
    }

    func testByteIdenticalCopiesAreNotAConflict() {
        let elements = [
            element(48, name: "RSN", raw: "0100"),
            element(48, name: "RSN", raw: "0100"),
        ]
        XCTAssertFalse(InformationElementAudit.summary(for: elements).hasDefect)
    }
}
