import Foundation

/// A CSV export as LanFi writes it: a header, rows, RFC 4180 quoting and one
/// trailing newline.
///
/// Seven models each built their own `[String]` of lines, chose their own line
/// separator and quoted fields by hand — one wrapped every value in quotes, the
/// rest only when needed, and the HAR export alone omitted the trailing
/// newline. One shape now covers all of them.
public struct CSVDocument {
    public var header: [String]
    public var rows: [[String]]
    public var trailingNewline: Bool

    public init(header: [String], rows: [[String]], trailingNewline: Bool = true) {
        self.header = header
        self.rows = rows
        self.trailingNewline = trailingNewline
    }

    public var text: String {
        let lines = ([header] + rows).map { row in
            row.map(\.csvQuoted).joined(separator: ",")
        }
        return lines.joined(separator: "\n") + (trailingNewline ? "\n" : "")
    }
}
