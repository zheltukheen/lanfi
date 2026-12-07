import XCTest

/// G30 — the compare sheet lists only what differs, with stable keys.
final class DecodedFieldDiffTests: XCTestCase {
    private func field(_ key: String, _ value: String) -> DecodedField {
        DecodedField(key: key, label: key, group: .radio, value: value)
    }

    func testEqualNetworksProduceAnEmptyDiff() {
        let fields = [field("radio.frequency", "5180 MHz"), field("security.pmf", "Yes")]
        XCTAssertTrue(DecodedFieldDiff.compare(left: fields, right: fields).isEmpty)
    }

    func testAChangedValueIsOneRow() {
        let rows = DecodedFieldDiff.compare(
            left: [field("radio.frequency", "5180 MHz")],
            right: [field("radio.frequency", "5200 MHz")])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.key, "radio.frequency")
        XCTAssertEqual(rows.first?.change, .changed)
        XCTAssertEqual(rows.first?.left, "5180 MHz")
        XCTAssertEqual(rows.first?.right, "5200 MHz")
    }

    func testFieldsOnlyOneSideCarriesKeepTheirSide() {
        let rows = DecodedFieldDiff.compare(
            left: [field("a", "1"), field("only.left", "x")],
            right: [field("a", "1"), field("only.right", "y")])
        XCTAssertEqual(rows.map(\.key), ["only.left", "only.right"])
        XCTAssertEqual(rows.map(\.change), [.onlyLeft, .onlyRight])
        XCTAssertNil(rows[0].right)
        XCTAssertNil(rows[1].left)
    }

    func testChangesSortBeforeOneSidedFields() {
        let rows = DecodedFieldDiff.compare(
            left: [field("z.only", "1"), field("a.changed", "1")],
            right: [field("a.changed", "2")])
        XCTAssertEqual(rows.map(\.change), [.changed, .onlyLeft])
    }

    func testOrderIsDeterministicForEqualChanges() {
        let rows = DecodedFieldDiff.compare(
            left: [field("b", "1"), field("a", "1")],
            right: [field("b", "2"), field("a", "2")])
        XCTAssertEqual(rows.map(\.key), ["a", "b"])
    }
}
