import Foundation

/// A CSV export as LanFi writes it: a header, rows, RFC 4180 quoting and one
/// trailing newline.
///
/// Seven models each built their own `[String]` of lines, chose their own line
/// separator and quoted fields by hand — one wrapped every value in quotes, the
/// rest only when needed, and the HAR export alone omitted the trailing
/// newline. One shape now covers all of them.
struct CSVDocument {
    var header: [String]
    var rows: [[String]]
    var trailingNewline = true

    var text: String {
        let lines = ([header] + rows).map { row in
            row.map(\.csvQuoted).joined(separator: ",")
        }
        return lines.joined(separator: "\n") + (trailingNewline ? "\n" : "")
    }
}
