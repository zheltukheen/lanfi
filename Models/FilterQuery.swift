import Foundation

/// A boolean tree of `field:value` tests, parsed from the filter bar's query
/// field.
///
/// The row editor stores a flat rule list plus an all/any switch, so a query it
/// can display is one conjunction or one disjunction; a mixed tree stays in the
/// text field and is evaluated here. Nothing in this file touches the network,
/// the UI or CoreWLAN, so the grammar can be tested headless.
indirect enum FilterExpression: Equatable {
    case rule(NetworkFilterRule)
    case and([FilterExpression])
    case or([FilterExpression])

    func matches(_ network: NetworkModel, metrics: NetworkMetrics?, connectedBSSID: String?) -> Bool {
        switch self {
        case .rule(let rule):
            return NetworkFilterEngine.evaluate(
                rule, network: network, metrics: metrics, connectedBSSID: connectedBSSID)
        case .and(let children):
            return children.allSatisfy {
                $0.matches(network, metrics: metrics, connectedBSSID: connectedBSSID)
            }
        case .or(let children):
            return children.contains {
                $0.matches(network, metrics: metrics, connectedBSSID: connectedBSSID)
            }
        }
    }

    /// The rule rows that say exactly the same thing, or nil when the tree mixes
    /// `AND` with `OR` and no flat list can express it.
    var flatRows: (matchAll: Bool, rules: [NetworkFilterRule])? {
        if case .rule(let rule) = self { return (true, [rule]) }
        if let rules = Self.rules(in: self, matchAll: true) { return (true, rules) }
        if let rules = Self.rules(in: self, matchAll: false) { return (false, rules) }
        return nil
    }

    private static func rules(in expression: FilterExpression, matchAll: Bool) -> [NetworkFilterRule]? {
        switch expression {
        case .rule(let rule):
            return [rule]
        case .and(let children):
            guard matchAll else { return nil }
            var rows: [NetworkFilterRule] = []
            for child in children {
                guard let childRows = rules(in: child, matchAll: true) else { return nil }
                rows.append(contentsOf: childRows)
            }
            return rows
        case .or(let children):
            guard !matchAll else { return nil }
            var rows: [NetworkFilterRule] = []
            for child in children {
                guard let childRows = rules(in: child, matchAll: false) else { return nil }
                rows.append(contentsOf: childRows)
            }
            return rows
        }
    }
}

/// Why a query did not parse. Positions are zero-based character offsets; the UI
/// prints them one-based, which is what a text field's caret shows.
enum FilterQueryError: Error, Equatable {
    case unknownField(String, position: Int)
    case missingValue(field: String, position: Int)
    case unexpectedToken(String, position: Int)
    case missingOperand(position: Int)
    case unbalancedParenthesis(position: Int)
}

/// Bounded grammar for the filter bar:
///
///     query      := and ( OR and )*
///     and        := term ( AND term )*
///     term       := "(" query ")" | predicate
///     predicate  := field ":" comparator? value
///
/// `AND` binds tighter than `OR`, keywords are case-insensitive, parentheses
/// group either, and a quoted value (`ssid:"Guest WiFi"`) may contain spaces and
/// an escaped quote. A bare value runs until whitespace or a parenthesis, so a
/// BSSID keeps its colons. The comparator is optional: `=` when it is missing
/// for a numeric field, `~` (contains) for a text field.
enum FilterQueryParser {
    static func parse(_ text: String) throws -> FilterExpression {
        var parser = Parser(text)
        return try parser.parseQuery()
    }

    private struct Parser {
        private let characters: [Character]
        private var index = 0

        init(_ text: String) { characters = Array(text) }

        private var isAtEnd: Bool { index >= characters.count }
        private var current: Character? { isAtEnd ? nil : characters[index] }

        mutating func parseQuery() throws -> FilterExpression {
            skipSpaces()
            guard !isAtEnd else { throw FilterQueryError.missingOperand(position: index) }
            let expression = try parseOr()
            skipSpaces()
            if let character = current {
                throw FilterQueryError.unexpectedToken(String(character), position: index)
            }
            return expression
        }

        private mutating func parseOr() throws -> FilterExpression {
            var parts = [try parseAnd()]
            while consumeKeyword("OR") { parts.append(try parseAnd()) }
            return parts.count == 1 ? parts[0] : .or(parts)
        }

        private mutating func parseAnd() throws -> FilterExpression {
            var parts = [try parseTerm()]
            while consumeKeyword("AND") { parts.append(try parseTerm()) }
            return parts.count == 1 ? parts[0] : .and(parts)
        }

        private mutating func parseTerm() throws -> FilterExpression {
            skipSpaces()
            if isAtEnd || current == ")" {
                throw FilterQueryError.missingOperand(position: index)
            }
            if current == "(" {
                let opening = index
                index += 1
                let inner = try parseOr()
                skipSpaces()
                guard current == ")" else {
                    throw FilterQueryError.unbalancedParenthesis(position: opening)
                }
                index += 1
                return inner
            }
            if peekKeyword("AND") || peekKeyword("OR") {
                throw FilterQueryError.missingOperand(position: index)
            }
            return .rule(try parsePredicate())
        }

        private mutating func parsePredicate() throws -> NetworkFilterRule {
            skipSpaces()
            let fieldStart = index
            let name = take { $0.isLetter || $0.isNumber || $0 == "_" }
            guard !name.isEmpty else {
                throw FilterQueryError.unexpectedToken(current.map(String.init) ?? "", position: index)
            }
            guard let field = FilterQueryFields.field(named: name) else {
                throw FilterQueryError.unknownField(name, position: fieldStart)
            }
            skipSpaces()
            guard current == ":" else {
                throw FilterQueryError.unexpectedToken(name, position: fieldStart)
            }
            index += 1
            skipSpaces()

            let operatorStart = index
            let rawOperator = take { "><=!~".contains($0) }
            guard FilterQueryOperator.isSupported(rawOperator) else {
                throw FilterQueryError.unexpectedToken(
                    rawOperator.isEmpty ? String(current ?? " ") : rawOperator,
                    position: operatorStart)
            }
            skipSpaces()

            let valueStart = index
            let value: String
            if current == "\"" {
                value = try quotedValue(startingAt: valueStart)
            } else {
                value = take { !$0.isWhitespace && $0 != "(" && $0 != ")" }
            }
            guard !value.isEmpty else {
                throw FilterQueryError.missingValue(field: name, position: valueStart)
            }
            return NetworkFilterRule(
                field: field,
                op: FilterQueryOperator.operator(for: rawOperator, field: field),
                value: FilterQueryFields.canonical(value, for: field))
        }

        private mutating func quotedValue(startingAt start: Int) throws -> String {
            index += 1
            var literal = ""
            var closed = false
            while let character = current {
                index += 1
                if character == "\\", let escaped = current {
                    literal.append(escaped)
                    index += 1
                } else if character == "\"" {
                    closed = true
                    break
                } else {
                    literal.append(character)
                }
            }
            guard closed else { throw FilterQueryError.unexpectedToken("\"", position: start) }
            return literal
        }

        private mutating func skipSpaces() {
            while let character = current, character.isWhitespace { index += 1 }
        }

        private mutating func take(while matches: (Character) -> Bool) -> String {
            let start = index
            while let character = current, matches(character) { index += 1 }
            return String(characters[start..<index])
        }

        private mutating func consumeKeyword(_ keyword: String) -> Bool {
            var cursor = index
            while cursor < characters.count, characters[cursor].isWhitespace { cursor += 1 }
            let start = cursor
            while cursor < characters.count, characters[cursor].isLetter { cursor += 1 }
            guard start < cursor,
                String(characters[start..<cursor]).caseInsensitiveCompare(keyword) == .orderedSame
            else { return false }
            index = cursor
            return true
        }

        private func peekKeyword(_ keyword: String) -> Bool {
            var cursor = index
            while cursor < characters.count, characters[cursor].isWhitespace { cursor += 1 }
            let start = cursor
            while cursor < characters.count, characters[cursor].isLetter { cursor += 1 }
            guard start < cursor,
                String(characters[start..<cursor]).caseInsensitiveCompare(keyword) == .orderedSame
            else { return false }
            // A keyword is a whole word: `ssid:and` is a value, not the connective.
            return cursor >= characters.count || characters[cursor].isWhitespace
                || characters[cursor] == "(" || characters[cursor] == ")"
        }
    }
}

enum FilterQueryFields {
    static func field(named name: String) -> NetworkFilterField? {
        aliases[name.lowercased()]
    }

    static func isNumeric(_ field: NetworkFilterField) -> Bool {
        switch field {
        case .channel, .width, .signal, .noise, .snr, .quality, .clients, .utilization,
            .hidden, .connected:
            return true
        case .ssid, .bssid, .vendor, .band, .security, .mode, .generation, .apName, .country:
            return false
        }
    }

    /// Values a rule compares against are the ones the table shows, so `band:5G`
    /// has to become `5GHz` and `connected:yes` has to become `true` before the
    /// rule can match a network.
    static func canonical(_ value: String, for field: NetworkFilterField) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        switch field {
        case .band:
            switch trimmed.lowercased().replacingOccurrences(of: " ", with: "") {
            case "2", "2g", "24", "2.4", "2.4g", "2.4ghz", "24ghz": return "2.4GHz"
            case "5", "5g", "5ghz": return "5GHz"
            case "6", "6g", "6e", "6ghz": return "6GHz"
            case "other", "unknown", "none": return "Other"
            default: return trimmed
            }
        case .hidden, .connected:
            switch trimmed.lowercased() {
            case "yes", "y", "on", "1", "true": return "true"
            case "no", "n", "off", "0", "false": return "false"
            default: return trimmed
            }
        default:
            return trimmed
        }
    }

    /// Query spellings people type, mapped to the field the row editor shows.
    static let aliases: [String: NetworkFilterField] = [
        "ssid": .ssid, "network": .ssid,
        "bssid": .bssid, "mac": .bssid,
        "vendor": .vendor, "oui": .vendor,
        "band": .band,
        "channel": .channel, "ch": .channel,
        "width": .width, "bw": .width,
        "security": .security, "sec": .security, "auth": .security,
        "mode": .mode, "phy": .mode,
        "generation": .generation, "gen": .generation, "wifi": .generation,
        "signal": .signal, "rssi": .signal, "dbm": .signal,
        "noise": .noise,
        "snr": .snr,
        "quality": .quality, "score": .quality,
        "clients": .clients, "stations": .clients,
        "utilization": .utilization, "util": .utilization, "cu": .utilization,
        "apname": .apName, "ap": .apName,
        "country": .country, "cc": .country,
        "hidden": .hidden,
        "connected": .connected, "current": .connected,
    ]
}

private enum FilterQueryOperator {
    static func isSupported(_ raw: String) -> Bool {
        ["", "=", "!=", ">", ">=", "<", "<=", "~", "!~", "=~"].contains(raw)
    }

    static func `operator`(for raw: String, field: NetworkFilterField) -> NetworkFilterOperator {
        switch raw {
        case "=": return .equals
        case "!=": return .notEquals
        case ">": return .greaterThan
        case ">=": return .greaterOrEqual
        case "<": return .lessThan
        case "<=": return .lessOrEqual
        case "~": return .contains
        case "!~": return .notContains
        case "=~": return .matchesRegex
        default: return FilterQueryFields.isNumeric(field) ? .equals : .contains
        }
    }
}
