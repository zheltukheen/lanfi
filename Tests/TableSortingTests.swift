import XCTest

struct TableSortingRow: Identifiable {
    let id: Int
    let name: String?
    let value: Double?
}

final class TableSortingTests: XCTestCase {
    private func sorter(ascending: Bool = true) -> TableSorter<TableSortingRow> {
        TableSorter(
            columns: [
                SortColumn(id: "value", title: "Value", value: { .number($0.value) }),
                SortColumn(id: "name", title: "Name", value: { .text($0.name) }),
            ],
            initialKey: "value",
            ascending: ascending)
    }

    func testNilSortsAfterZeroInAscendingOrder() {
        let rows = [
            TableSortingRow(id: 1, name: "a", value: nil),
            TableSortingRow(id: 2, name: "b", value: 0),
            TableSortingRow(id: 3, name: "c", value: 10),
        ]
        XCTAssertEqual(sorter().sorted(rows).map(\.id), [2, 3, 1])
    }

    func testDescendingOrderReversesNumericValues() {
        let rows = [
            TableSortingRow(id: 1, name: "a", value: 1),
            TableSortingRow(id: 2, name: "b", value: 100),
            TableSortingRow(id: 3, name: "c", value: 10),
        ]
        XCTAssertEqual(sorter(ascending: false).sorted(rows).map(\.id), [2, 3, 1])
    }

    func testEqualValuesKeepOriginalOrder() {
        let rows = [
            TableSortingRow(id: 1, name: "a", value: 5),
            TableSortingRow(id: 2, name: "b", value: 5),
            TableSortingRow(id: 3, name: "c", value: 5),
        ]
        XCTAssertEqual(sorter().sorted(rows).map(\.id), [1, 2, 3])
    }

    func testGroupedSortKeepsChildrenWithTheirGroup() {
        let rows = [
            TableSortingRow(id: 10, name: "Group B", value: 2),
            TableSortingRow(id: 11, name: "child", value: 1),
            TableSortingRow(id: 20, name: "Group A", value: 1),
            TableSortingRow(id: 21, name: "child", value: 2),
        ]
        let grouping = AppTableGrouping<TableSortingRow>(isSectionStart: {
            $0.name?.hasPrefix("Group") == true
        })
        XCTAssertEqual(sorter().sorted(rows, grouping: grouping).map(\.id), [20, 21, 10, 11])
    }
}
