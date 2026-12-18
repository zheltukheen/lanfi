import Foundation

/// Validates tool arguments against the advertised `MCPToolSpec` schema before
/// a handler runs. Invalid arguments become an actionable `isError` result so
/// the model can correct them, as the MCP specification recommends.
enum MCPArgumentValidator {
    static func validate(name: String, arguments: [String: Any]) -> MCPToolOutcome? {
        guard let spec = MCPToolRegistry.all.first(where: { $0.name == name }) else { return nil }
        var errors: [String] = []
        let allowed = spec.properties.keys.sorted()

        for key in arguments.keys.sorted() where spec.properties[key] == nil {
            let hint =
                allowed.isEmpty ? "This tool takes no arguments." : "Allowed: \(allowed.joined(separator: ", "))."
            errors.append("\(key): unknown argument. \(hint)")
        }
        for key in spec.required where arguments[key] == nil {
            if key == "host" {
                errors.append("Pass `host`.")
            } else {
                errors.append("\(key): missing required argument.")
            }
        }
        for key in arguments.keys.sorted() {
            guard let schema = spec.properties[key] as? [String: Any],
                let value = arguments[key]
            else { continue }
            if let type = schema["type"] as? String {
                switch type {
                case "string":
                    if !(value is String) { errors.append("\(key): expected string.") }
                case "boolean":
                    if !(value is Bool) { errors.append("\(key): expected boolean.") }
                case "integer":
                    if let number = integerValue(value) {
                        if let minimum = schema["minimum"] as? Int, number < minimum {
                            errors.append("\(key): must be at least \(minimum); got \(number).")
                        }
                        if let maximum = schema["maximum"] as? Int, number > maximum {
                            errors.append("\(key): must be at most \(maximum); got \(number).")
                        }
                    } else {
                        errors.append("\(key): expected integer.")
                    }
                case "number":
                    if numberValue(value) == nil { errors.append("\(key): expected number.") }
                default:
                    break
                }
            }
            if let allowedValues = schema["enum"] as? [String], let string = value as? String,
                !allowedValues.contains(string)
            {
                errors.append("\(key): must be one of \(allowedValues.joined(separator: ", ")); got \(string).")
            }
        }

        guard !errors.isEmpty else { return nil }
        if errors == ["Pass `host`."] { return .error("Pass `host`.") }
        return .error("Invalid arguments for \(name):\n" + errors.joined(separator: "\n"))
    }

    private static func integerValue(_ value: Any) -> Int? {
        if value is Bool { return nil }
        if let int = value as? Int { return int }
        if let number = value as? NSNumber {
            let double = number.doubleValue
            guard double.isFinite, double.rounded() == double else { return nil }
            return number.intValue
        }
        return nil
    }

    private static func numberValue(_ value: Any) -> Double? {
        if value is Bool { return nil }
        if let double = value as? Double { return double.isFinite ? double : nil }
        if let int = value as? Int { return Double(int) }
        if let number = value as? NSNumber {
            let double = number.doubleValue
            return double.isFinite ? double : nil
        }
        return nil
    }
}
