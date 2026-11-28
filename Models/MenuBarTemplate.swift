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

    /// `%X` becomes its value, `%%` a literal percent, and an unknown `%X`
    /// renders as “?” so a typo is visible instead of silently disappearing.
    static func render(_ template: String, values: [Character: String]) -> String {
        var output = ""
        var index = template.startIndex
        while index < template.endIndex {
            let character = template[index]
            guard character == "%" else {
                output.append(character)
                index = template.index(after: index)
                continue
            }
            let next = template.index(after: index)
            guard next < template.endIndex else {
                output.append("%")
                break
            }
            let symbol = template[next]
            if symbol == "%" {
                output.append("%")
            } else if let value = values[symbol], !value.isEmpty {
                output.append(value)
            } else if knownSymbols.contains(symbol) {
                output.append("—")
            } else {
                output.append("?")
            }
            index = template.index(after: next)
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Tokens the template mentions but the engine cannot fill, for a settings
    /// warning.
    static func unknownTokens(in template: String) -> [Character] {
        var unknown: [Character] = []
        var index = template.startIndex
        while index < template.endIndex {
            let character = template[index]
            let next = template.index(after: index)
            if character == "%", next < template.endIndex {
                let symbol = template[next]
                if symbol != "%", !knownSymbols.contains(symbol), !unknown.contains(symbol) {
                    unknown.append(symbol)
                }
                index = template.index(after: next)
            } else {
                index = next
            }
        }
        return unknown
    }
}
