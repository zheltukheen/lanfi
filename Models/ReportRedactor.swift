import Foundation

/// Replaces identifying values in a Network Monitor report with stable aliases.
/// The function is pure and deterministic: equal values always get equal
/// aliases, and aliases do not carry the original value or its ordering.
enum ReportRedactor {
    private struct Rule {
        let pattern: String
        let namespace: String
        let canonical: (String) -> String?
    }

    private static let rules: [Rule] = [
        Rule(
            pattern: #"\b(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b"#, namespace: "mac",
            canonical: { ARPTableParser.normalizeMAC($0) }),
        Rule(
            pattern: #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#, namespace: "ip",
            canonical: { value in
                let parts = value.split(separator: ".")
                guard parts.count == 4, parts.allSatisfy({ Int($0).map { $0 <= 255 } ?? false })
                else { return nil }
                return parts.map { String(Int($0) ?? 0) }.joined(separator: ".")
            }),
        Rule(
            pattern: #"\b[0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,}(?:%[A-Za-z0-9_.-]+)?\b"#, namespace: "ip",
            canonical: { value in
                let parts = value.split(separator: "%", maxSplits: 1).map(String.init)
                guard !parts[0].isEmpty, !isMAC(parts[0]) else { return nil }
                return parts[0].lowercased()
            }),
        Rule(
            pattern: #"\b[A-Za-z0-9][A-Za-z0-9.-]*\.local\b"#, namespace: "host",
            canonical: { value in
                var host = value.lowercased()
                if host.hasSuffix(".") { host.removeLast() }
                return host
            }),
        Rule(
            pattern: #"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"#, namespace: "email",
            canonical: { value in
                if value.lowercased().hasPrefix("user-") { return nil }
                return value.lowercased()
            }),
        Rule(
            pattern: #"/Users/[^/\s]+"#, namespace: "user",
            canonical: { $0 }),
    ]

    private static func isMAC(_ value: String) -> Bool {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 6 && parts.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isHexDigit) }
    }

    static func redact(_ text: String) -> String {
        var replacements: [(value: String, alias: String)] = []
        var aliasByKey: [String: String] = [:]

        for rule in rules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern) else { continue }
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            var canonicals = Set<String>()
            var originalsByCanonical: [String: Set<String>] = [:]
            for match in matches {
                let raw = ns.substring(with: match.range)
                guard let canonical = rule.canonical(raw) else { continue }
                canonicals.insert(canonical)
                originalsByCanonical[canonical, default: []].insert(raw)
            }
            for canonical in canonicals.sorted() {
                let key = "\(rule.namespace)|\(canonical)"
                if aliasByKey[key] == nil {
                    let count = aliasByKey.values.filter { $0.hasPrefix("\(rule.namespace)-") }.count + 1
                    aliasByKey[key] = "\(rule.namespace)-\(count)"
                }
                if let alias = aliasByKey[key] {
                    for raw in originalsByCanonical[canonical] ?? [] {
                        replacements.append((raw, alias))
                    }
                }
            }
        }

        let sorted = replacements.sorted { $0.value.count > $1.value.count }
        var output = applySecretHeaders(applyContextRules(text))
        for replacement in sorted where !replacement.value.isEmpty {
            output = output.replacingOccurrences(of: replacement.value, with: replacement.alias)
        }
        return output
    }

    private static func applyContextRules(_ text: String) -> String {
        var result = text

        // URL userinfo: scheme://user:pass@host -> scheme://user-N@host
        if let regex = try? NSRegularExpression(
            pattern: #"((?:[A-Za-z][A-Za-z0-9+.\-]*://|//))([^/@\s]+)@"#)
        {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            if !matches.isEmpty {
                var users = Set<String>()
                for match in matches { users.insert(ns.substring(with: match.range(at: 2))) }
                var aliases: [String: String] = [:]
                for (index, user) in users.sorted().enumerated() { aliases[user] = "user-\(index + 1)" }
                for match in matches.reversed() {
                    let user = ns.substring(with: match.range(at: 2))
                    guard let userRange = Range(match.range(at: 2), in: result), let alias = aliases[user]
                    else { continue }
                    result.replaceSubrange(userRange, with: alias)
                }
            }
        }

        // Query and fragment values for common secret keys.
        if let regex = try? NSRegularExpression(
            pattern:
                #"([?&#](?:token|secret|pass(?:word)?|pwd|key|apikey|api_key|auth|sig|signature|session|code|otp)=)([^&#\s"'<>]+)"#,
            options: [.caseInsensitive])
        {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            var values = Set<String>()
            for match in matches { values.insert(ns.substring(with: match.range(at: 2))) }
            var aliases: [String: String] = [:]
            for (index, value) in values.sorted().enumerated() { aliases[value] = "secret-\(index + 1)" }
            for match in matches.reversed() {
                let value = ns.substring(with: match.range(at: 2))
                guard let range = Range(match.range(at: 2), in: result), let alias = aliases[value]
                else { continue }
                result.replaceSubrange(range, with: alias)
            }
        }

        // SSID lines in reports: keep the label, alias the value.
        if let regex = try? NSRegularExpression(
            pattern: #"(?im)^([ \t]*(?:SSID|ssid)[ \t]*[:=][ \t]*)(.+)$"#)
        {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            var values = Set<String>()
            for match in matches { values.insert(ns.substring(with: match.range(at: 2))) }
            var aliases: [String: String] = [:]
            for (index, value) in values.sorted().enumerated() { aliases[value] = "ssid-\(index + 1)" }
            for match in matches.reversed() {
                let value = ns.substring(with: match.range(at: 2))
                guard let range = Range(match.range(at: 2), in: result), let alias = aliases[value]
                else { continue }
                result.replaceSubrange(range, with: alias)
            }
        }

        // Generic password/token assignments, preserving the key.
        if let regex = try? NSRegularExpression(
            pattern: #"(?i)\b(password|secret|token|apikey|api_key|pwd|pass)\s*[:=]\s*([^\s,;&]+)"#)
        {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            var values = Set<String>()
            for match in matches {
                let value = ns.substring(with: match.range(at: 2))
                if !value.hasPrefix("secret-") { values.insert(value) }
            }
            var aliases: [String: String] = [:]
            for (index, value) in values.sorted().enumerated() { aliases[value] = "secret-\(index + 1)" }
            for match in matches.reversed() {
                let value = ns.substring(with: match.range(at: 2))
                guard let alias = aliases[value], let range = Range(match.range(at: 2), in: result)
                else { continue }
                result.replaceSubrange(range, with: alias)
            }
        }

        // UPnP XML free-text tags.
        for tag in [
            "friendlyName", "modelName", "modelDescription", "modelNumber", "manufacturer",
            "serialNumber", "UDN", "presentationURL", "NewPortMappingDescription",
            "NewInternalClient", "NewRemoteHost",
        ] {
            let pattern =
                "<(?i:\(NSRegularExpression.escapedPattern(for: tag)))>([^<]*)</(?i:\(NSRegularExpression.escapedPattern(for: tag)))>"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { continue }
            var values = Set<String>()
            for match in matches { values.insert(ns.substring(with: match.range(at: 1))) }
            var aliases: [String: String] = [:]
            for (index, value) in values.sorted().enumerated() { aliases[value] = "upnp-\(index + 1)" }
            for match in matches.reversed() {
                let value = ns.substring(with: match.range(at: 1))
                guard let range = Range(match.range(at: 1), in: result), let alias = aliases[value]
                else { continue }
                result.replaceSubrange(range, with: alias)
            }
        }
        return result
    }

    private static func applySecretHeaders(_ text: String) -> String {
        if let regex = try? NSRegularExpression(
            pattern:
                #"(?im)^([ \t]*(?:Proxy-)?(?:Authorization|Cookie|Set-Cookie|X-API-Key|X-Auth-Token)[ \t]*:[ \t]*[A-Za-z]*[ \t]*)(.+)$"#
        ) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            var values = Set<String>()
            for match in matches { values.insert(ns.substring(with: match.range(at: 2))) }
            var aliases: [String: String] = [:]
            for (index, value) in values.sorted().enumerated() { aliases[value] = "secret-\(index + 1)" }
            var result = text
            for match in matches.reversed() {
                let value = ns.substring(with: match.range(at: 2))
                guard let range = Range(match.range(at: 2), in: result), let alias = aliases[value]
                else { continue }
                result.replaceSubrange(range, with: alias)
            }
            return result
        }
        return text
    }

    static func markdown(from text: String, title: String) -> String {
        let body = redact(text)
        return "# \(title)\n\n\(body)\n"
    }
}

/// Writes the exported report safely. Existing files are replaced through an
/// OS-provided staging directory on the same volume, which also works under
/// App Sandbox grants for a user-selected file.
enum ReportFileWriter {
    static func write(_ text: String, to url: URL) throws {
        let data = Data(text.utf8)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            let directory = try fm.url(
                for: .itemReplacementDirectory, in: .userDomainMask,
                appropriateFor: url, create: true)
            defer { try? fm.removeItem(at: directory) }
            let staged = directory.appendingPathComponent(url.lastPathComponent)
            try data.write(to: staged, options: .atomic)
            _ = try fm.replaceItemAt(url, withItemAt: staged)
        } else {
            try data.write(to: url, options: .atomic)
        }
    }
}
