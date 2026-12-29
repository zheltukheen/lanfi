import Foundation
import LanFiCore

/// One row of the raw information-element table. The decoded key and value
/// come from the same `DecodedFieldCatalog` used by table columns and CSV
/// export, so the raw view and the decoded field view cannot disagree.
struct RawDataElementRow: Identifiable, Equatable {
    let element: InformationElement
    let decodedKey: String?
    let decodedValue: String?

    var id: String { element.id }
}

enum RawDataPresentation {
    static func rows(for network: NetworkModel) -> [RawDataElementRow] {
        var occurrences: [Int: Int] = [:]
        return network.informationElements.map { element in
            let occurrence = occurrences[element.elementId, default: 0]
            occurrences[element.elementId] = occurrence + 1
            let key = "ie.element.\(element.elementId).\(occurrence)"
            let value = DecodedFieldCatalog.value(for: key, network: network)
            return RawDataElementRow(
                element: element,
                decodedKey: value == nil ? nil : key,
                decodedValue: value)
        }
    }

    static func copyText(for network: NetworkModel) -> String {
        let rows = rows(for: network)
        return rows.map { row in
            var lines = [
                "\(row.element.name) (ID \(row.element.elementId), \(row.element.length) bytes)"
            ]
            lines.append(contentsOf: row.element.detailLines)
            if let key = row.decodedKey, let value = row.decodedValue {
                lines.append("Decoded \(key): \(value)")
            }
            if !row.element.rawHex.isEmpty { lines.append("Raw: \(row.element.rawHex)") }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    /// CSV with one row per information element. Raw hex is quoted in full, so
    /// long elements are not truncated by the export.
    static func exportCSV(for network: NetworkModel) -> String {
        let header = [
            "Element ID", "Length", "Name", "Summary", "Decoded field", "Decoded value", "Raw hex",
        ]
        func quote(_ value: String) -> String {
            "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        var lines = [header.map(quote).joined(separator: ",")]
        for row in rows(for: network) {
            let element = row.element
            let columns = [
                String(element.elementId),
                String(element.length),
                element.name,
                element.summary,
                row.decodedKey ?? "",
                row.decodedValue ?? "",
                element.rawHex,
            ]
            lines.append(columns.map(quote).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }
}
