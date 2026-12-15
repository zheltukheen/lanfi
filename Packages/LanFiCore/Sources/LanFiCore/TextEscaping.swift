import Foundation

/// The two text-escaping rules the app's exports need. Ten private helpers
/// lived in models, views and exporters; three of the HTML ones escaped only
/// `&` and `<`, so the same name meant different output depending on the file.
/// Both rules live here now.
extension String {
    /// HTML/XML text escaping. Covers the five characters that can end a text
    /// node or an attribute value, so one helper is safe in both positions.
    public var htmlEscaped: String {
        var result = ""
        result.reserveCapacity(count)
        for character in self {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&#39;"
            default: result.append(character)
            }
        }
        return result
    }

    /// RFC 4180 field: quoted only when it contains a comma, a quote or a line
    /// break, with inner quotes doubled. A newline forces quoting in every
    /// copy but one, so the shared rule always checks for it.
    public var csvQuoted: String {
        guard contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" })
        else { return self }
        return "\"" + replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
