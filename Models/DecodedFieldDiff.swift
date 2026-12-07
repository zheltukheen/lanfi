import Foundation

/// G30 — differences between two networks' decoded fields, keyed by the
/// catalogue's stable keys.
///
/// Identical values are omitted: the sheet answers "what changed on this AP?",
/// so a field both networks carry with the same value is noise. A field only one
/// network carries stays in the list as `onlyLeft` / `onlyRight` rather than
/// looking like a value that changed to nothing.
enum DecodedFieldDiff {
    enum Change: String, Equatable {
        case changed
        case onlyLeft
        case onlyRight
    }

    struct Row: Identifiable, Equatable {
        let key: String
        let label: String
        let left: String?
        let right: String?
        let change: Change

        var id: String { key }
    }

    static func compare(_ left: NetworkModel, _ right: NetworkModel) -> [Row] {
        compare(
            left: DecodedFieldCatalog.fields(for: left),
            right: DecodedFieldCatalog.fields(for: right))
    }

    static func compare(left: [DecodedField], right: [DecodedField]) -> [Row] {
        let leftByKey = Dictionary(left.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let rightByKey = Dictionary(right.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

        var rows: [Row] = []
        for field in left {
            guard let other = rightByKey[field.key] else {
                rows.append(
                    Row(
                        key: field.key, label: field.label, left: field.value, right: nil,
                        change: .onlyLeft))
                continue
            }
            guard other.value != field.value else { continue }
            rows.append(
                Row(
                    key: field.key, label: field.label, left: field.value, right: other.value,
                    change: .changed))
        }
        for field in right where leftByKey[field.key] == nil {
            rows.append(
                Row(
                    key: field.key, label: field.label, left: nil, right: field.value,
                    change: .onlyRight))
        }

        // Changes first, then fields that only exist on one side; inside a
        // group the stable key keeps the order deterministic across scans.
        return rows.sorted { first, second in
            let firstRank = rank(first.change)
            let secondRank = rank(second.change)
            if firstRank != secondRank { return firstRank < secondRank }
            return first.key < second.key
        }
    }

    private static func rank(_ change: Change) -> Int {
        switch change {
        case .changed: return 0
        case .onlyLeft: return 1
        case .onlyRight: return 2
        }
    }
}
