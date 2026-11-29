import Foundation

/// G16: a small display pattern for the menu-bar label, in the spirit of WiFi
/// Signal's `%N | Ch %C@%W MHz`. It only substitutes values; layout, escaping
/// and validation stay testable here rather than in the view.
enum MenuBarTemplate {
    struct Token: Identifiable {
        let symbol: Character
        let name: String
        var id: Character { symbol }
        var placeholder: String { "%\(symbol)" }
    }

    static let tokens: [Token] = [
        Token(symbol: "N", name: "Network name"),
        Token(symbol: "C", name: "Channel"),
        Token(symbol: "W", name: "Width in MHz"),
        Token(symbol: "B", name: "Band"),
        Token(symbol: "S", name: "Signal"),
        Token(symbol: "Q", name: "Quality"),
        Token(symbol: "T", name: "Throughput"),
        Token(symbol: "L", name: "Latency"),
        Token(symbol: "R", name: "Route latency"),
    ]

    static let knownSymbols = Set(tokens.map(\.symbol))

    private enum Segment {
        case text(Character)
        case token(Character)
    }

    /// One pass over the template: literal characters, plus `%X` tokens. `%%`
    /// becomes a literal percent and a trailing lone `%` stays one.
    private static func segments(of template: String) -> [Segment] {
        var segments: [Segment] = []
        var index = template.startIndex
        while index < template.endIndex {
            let character = template[index]
            let next = template.index(after: index)
            guard character == "%", next < template.endIndex else {
                segments.append(.text(character))
                index = next
                continue
            }
            let symbol = template[next]
            segments.append(symbol == "%" ? .text("%") : .token(symbol))
            index = template.index(after: next)
        }
        return segments
    }

    /// `%X` becomes its value, `%%` a literal percent, and an unknown `%X`
    /// renders as “?” so a typo is visible instead of silently disappearing. A
    /// known token the engine has no value for shows as “—”.
    static func render(_ template: String, values: [Character: String]) -> String {
        var output = ""
        for segment in segments(of: template) {
            switch segment {
            case .text(let character):
                output.append(character)
            case .token(let symbol):
                if let value = values[symbol], !value.isEmpty {
                    output.append(value)
                } else {
                    output.append(knownSymbols.contains(symbol) ? "—" : "?")
                }
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Tokens the template mentions but the engine cannot fill, for a settings
    /// warning.
    static func unknownTokens(in template: String) -> [Character] {
        var unknown: [Character] = []
        for case .token(let symbol) in segments(of: template)
        where !knownSymbols.contains(symbol) && !unknown.contains(symbol) {
            unknown.append(symbol)
        }
        return unknown
    }
}
