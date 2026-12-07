import XCTest

final class FilterQueryTests: XCTestCase {
    private let lab = makeNetwork(
        bssid: "AA:BB:CC:00:00:01", ssid: "Lab", band: .band5, channel: 36, signal: -55)
    private let guest = makeNetwork(
        bssid: "AA:BB:CC:00:00:02", ssid: "Guest WiFi", band: .band6, channel: 37, signal: -70)
    private let weakLab = makeNetwork(
        bssid: "AA:BB:CC:00:00:03", ssid: "Lab", band: .band5, channel: 44, signal: -82)
    private let probe = makeNetwork(
        bssid: "AA:BB:CC:00:00:04", ssid: "Probe", band: .band24, channel: 6, signal: -78)

    private var all: [NetworkModel] { [lab, guest, weakLab, probe] }

    private func matches(_ query: String, _ network: NetworkModel) throws -> Bool {
        try FilterQueryParser.parse(query).matches(network, metrics: nil, connectedBSSID: nil)
    }

    // MARK: - Grammar

    func testBandAliasAndNumericComparator() throws {
        XCTAssertTrue(try matches("band:5G AND rssi:>-60", lab))
        XCTAssertFalse(try matches("band:5G AND rssi:>-60", weakLab))
        XCTAssertFalse(try matches("band:5 AND rssi:>-60", guest), "6 GHz is not 5 GHz")
    }

    func testAndBindsTighterThanOr() throws {
        let query = "ssid:Probe OR ssid:Guest AND rssi:>-75"
        XCTAssertTrue(try matches(query, probe), "the left OR arm alone must be enough")
        XCTAssertTrue(try matches(query, guest))
        XCTAssertFalse(try matches(query, weakLab))
    }

    func testParenthesesOverridePrecedence() throws {
        let query = "(ssid:Probe OR ssid:Guest) AND rssi:>-75"
        XCTAssertFalse(try matches(query, probe))
        XCTAssertTrue(try matches(query, guest))
    }

    func testQuotedValuesKeepSpacesAndColons() throws {
        XCTAssertTrue(try matches(#"ssid:"Guest WiFi""#, guest))
        XCTAssertFalse(try matches(#"ssid:"Guest WiFi""#, lab))
        XCTAssertTrue(try matches("bssid:aa:bb:cc:00:00:01", lab))
        XCTAssertEqual(
            try FilterQueryParser.parse(#"ssid:"a\"b""#).flatRows?.rules.first?.value, #"a"b"#)
    }

    func testMissingComparatorPicksEqualsForNumbersAndContainsForText() throws {
        XCTAssertTrue(try matches("ssid:lab", lab))
        XCTAssertTrue(try matches("signal:-55", lab))
        XCTAssertFalse(try matches("signal:-55", weakLab))
        XCTAssertTrue(try matches("vendor:TEST", lab))
    }

    func testInclusiveComparatorsAndNegation() throws {
        XCTAssertTrue(try matches("signal:>=-55", lab))
        XCTAssertFalse(try matches("signal:>=-55", weakLab))
        XCTAssertTrue(try matches("signal:<=-80", weakLab))
        XCTAssertTrue(try matches("ssid:Lab AND security:!=Open", lab))
        XCTAssertTrue(try matches("ssid:Lab AND ssid:!~Guest", lab))
        XCTAssertTrue(try matches(#"bssid:=~^aa:bb"#, lab))
    }

    func testBooleanAliases() throws {
        let expression = try FilterQueryParser.parse("connected:yes")
        XCTAssertTrue(expression.matches(lab, metrics: nil, connectedBSSID: lab.bssid))
        XCTAssertFalse(expression.matches(lab, metrics: nil, connectedBSSID: guest.bssid))
        XCTAssertTrue(try matches("hidden:false", lab))
        XCTAssertTrue(try matches("band:5", weakLab))
        XCTAssertTrue(try matches("band:2.4GHz", probe))
    }

    // MARK: - Errors

    func testUnknownFieldIsReportedWithItsPosition() {
        XCTAssertThrowsError(try FilterQueryParser.parse("rssi2:-60")) { error in
            XCTAssertEqual(error as? FilterQueryError, .unknownField("rssi2", position: 0))
        }
    }

    func testBadComparatorIsReported() {
        XCTAssertThrowsError(try FilterQueryParser.parse("signal:>>-60")) { error in
            XCTAssertEqual(error as? FilterQueryError, .unexpectedToken(">>", position: 7))
        }
    }

    func testMissingValueAndParenthesisAreReported() {
        XCTAssertThrowsError(try FilterQueryParser.parse("signal:")) { error in
            XCTAssertEqual(error as? FilterQueryError, .missingValue(field: "signal", position: 7))
        }
        XCTAssertThrowsError(try FilterQueryParser.parse("(band:5G")) { error in
            XCTAssertEqual(error as? FilterQueryError, .unbalancedParenthesis(position: 0))
        }
    }

    func testDanglingConnectiveAndEmptyTextNeedACondition() {
        for text in ["band:5G AND", "", "   ", "AND band:5G", "band:5G OR "] {
            XCTAssertThrowsError(try FilterQueryParser.parse(text), text) { error in
                guard case .missingOperand? = error as? FilterQueryError else {
                    return XCTFail("expected a missing operand for “\(text)”")
                }
            }
        }
    }

    // MARK: - Rows

    func testFlatQueryBecomesTheSamePredicateAsRows() throws {
        for (query, matchAll) in [("band:5G AND rssi:>-75", true), ("ssid:Probe OR ssid:Guest", false)] {
            let expression = try FilterQueryParser.parse(query)
            let filter = try XCTUnwrap(CustomFilter(query: query, name: "q"))
            XCTAssertEqual(filter.matchAll, matchAll)
            XCTAssertEqual(filter.rules.count, 2)
            for network in all {
                XCTAssertEqual(
                    filter.matches(network, metrics: nil, connectedBSSID: nil),
                    expression.matches(network, metrics: nil, connectedBSSID: nil),
                    "\(query) differs for \(network.ssid)")
            }
        }
    }

    func testMixedQueryCannotBecomeRows() throws {
        let mixed = "ssid:Probe OR ssid:Guest AND rssi:>-75"
        XCTAssertNil(try FilterQueryParser.parse(mixed).flatRows)
        XCTAssertNil(CustomFilter(query: mixed, name: "q"))
        XCTAssertNil(
            try FilterQueryParser.parse("ssid:Probe AND (band:5G OR band:6G)").flatRows)
        XCTAssertNotNil(try FilterQueryParser.parse("(ssid:Probe AND band:5G)").flatRows)
    }
}
