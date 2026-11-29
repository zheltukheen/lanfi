import XCTest

/// G4: a promoted `field:<key>` column sorts through the same path as a built-in
/// column — numeric values compare as numbers, missing values stay at one end,
/// equal keys fall back to the id, and an unknown key leaves the table alone.
final class NetworkSorterTests: XCTestCase {
    private func sorter() -> NetworkSorter {
        NetworkSorter(
            formatter: NetworkColumnFormatter(
                signalDisplayMode: .dbm, connectedBSSID: nil, metricsByNetworkId: [:]))
    }

    private func ids(_ networks: [NetworkModel]) -> [String] {
        networks.map(\.id)
    }

    func testFieldColumnComparesNumbersNotText() {
        let networks = [
            makeNetwork(id: "b", utilization: 12),
            makeNetwork(id: "a", utilization: 5),
        ]
        let ascending = sorter().sorted(networks, by: "field:radio.utilization", ascending: true)
        XCTAssertEqual(ids(ascending), ["a", "b"], "\"5%\" must come before \"12%\"")
        let descending = sorter().sorted(networks, by: "field:radio.utilization", ascending: false)
        XCTAssertEqual(ids(descending), ["b", "a"])
    }

    func testMissingFieldValuesStayAtOneEnd() {
        let present = makeNetwork(id: "a", utilization: 5)
        let missing = makeNetwork(id: "b", utilization: nil)
        let ascending = sorter().sorted(
            [missing, present], by: "field:radio.utilization", ascending: true)
        XCTAssertEqual(ids(ascending), ["b", "a"])
        let descending = sorter().sorted(
            [missing, present], by: "field:radio.utilization", ascending: false)
        XCTAssertEqual(ids(descending), ["a", "b"])
    }

    func testFieldColumnTiesFallBackToTheID() {
        let networks = [makeNetwork(id: "b", utilization: 5), makeNetwork(id: "a", utilization: 5)]
        let sorted = sorter().sorted(networks, by: "field:radio.utilization", ascending: true)
        XCTAssertEqual(ids(sorted), ["a", "b"])
        let reversed = sorter().sorted(networks, by: "field:radio.utilization", ascending: false)
        XCTAssertEqual(ids(reversed), ["a", "b"], "Ties keep the id order in both directions")
    }

    func testTextFieldColumnSortsAlphabetically() {
        let yes = makeNetwork(id: "a", pmfRequired: true)
        let no = makeNetwork(id: "b", pmfRequired: false)
        let sorted = sorter().sorted([yes, no], by: "field:security.pmf", ascending: true)
        XCTAssertEqual(ids(sorted), ["b", "a"], "No sorts before Yes")
    }

    func testBuiltInColumnKeepsItsOwnSemantics() {
        let networks = [
            makeNetwork(id: "a", signal: -60),
            makeNetwork(id: "b", signal: -80),
            makeNetwork(id: "c", signal: -40),
        ]
        let ascending = sorter().sorted(networks, by: ColumnId.signal.rawValue, ascending: true)
        XCTAssertEqual(ids(ascending), ["b", "a", "c"])
        let descending = sorter().sorted(networks, by: ColumnId.signal.rawValue, ascending: false)
        XCTAssertEqual(ids(descending), ["c", "a", "b"])
    }

    func testUnknownOrAbsentKeyLeavesTheOrderAlone() {
        let networks = [
            makeNetwork(id: "c", signal: -60),
            makeNetwork(id: "a", signal: -80),
            makeNetwork(id: "b", signal: -40),
        ]
        XCTAssertEqual(ids(sorter().sorted(networks, by: nil, ascending: true)), ["c", "a", "b"])
        XCTAssertEqual(
            ids(sorter().sorted(networks, by: "bogus", ascending: true)), ["c", "a", "b"])
    }
}
