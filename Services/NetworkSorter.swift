import Foundation

/// One sort path for the analyzer table. A `field:<key>` key reads the decoded
/// field catalogue, every other key is a `ColumnId`; both answer with a
/// `ComparisonResult`, so the direction and the id tie-break happen once here
/// and a promoted field column sorts exactly like a built-in one.
struct NetworkSorter {
    let formatter: NetworkColumnFormatter

    /// Nil when the key is neither a field key nor a known column, which keeps
    /// a stale key from reordering the table.
    func comparison(_ first: NetworkModel, _ second: NetworkModel, by key: String)
        -> ComparisonResult?
    {
        if key.hasPrefix("field:") {
            let fieldKey = String(key.dropFirst("field:".count))
            return DecodedFieldOrdering.compare(
                DecodedFieldCatalog.value(for: fieldKey, network: first),
                DecodedFieldCatalog.value(for: fieldKey, network: second))
        }
        guard let column = ColumnId(rawValue: key) else { return nil }
        return formatter.comparison(first, second, by: column)
    }

    func sorted(_ networks: [NetworkModel], by key: String?, ascending: Bool) -> [NetworkModel] {
        guard let key, networks.count > 1, isKnown(key) else { return networks }
        return networks.sorted { first, second in
            guard let order = comparison(first, second, by: key), order != .orderedSame else {
                return first.id < second.id
            }
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }
    }

    private func isKnown(_ key: String) -> Bool {
        key.hasPrefix("field:") || ColumnId(rawValue: key) != nil
    }
}
