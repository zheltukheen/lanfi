import Foundation

/// One active line of `/etc/hosts`.
struct HostsEntry: Identifiable, Equatable, Sendable {
    let id: String
    let address: String
    let names: [String]
    let lineNumber: Int

    var hasLocalName: Bool {
        names.contains { $0.lowercased().hasSuffix(".local") }
    }

    var hasAppleName: Bool {
        names.contains { name in
            let lower = name.lowercased()
            return lower == "apple.com" || lower.hasSuffix(".apple.com")
                || lower == "icloud.com" || lower.hasSuffix(".icloud.com")
        }
    }
}

/// One file in `/etc/resolver`, which applies only to its own domain.
struct ResolverFile: Identifiable, Equatable, Sendable {
    let id: String
    let domain: String
    let nameservers: [String]
    let searchDomains: [String]
    let port: Int?
}

enum HostsParser {
    static func parse(_ text: String) -> [HostsEntry] {
        var result: [HostsEntry] = []
        for (index, rawLine) in text.split(whereSeparator: \.isNewline).enumerated() {
            let lineNumber = index + 1
            let body =
                rawLine.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            let fields = body.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard fields.count >= 2 else { continue }
            let address = fields[0]
            guard address.contains(".") || address.contains(":") else { continue }
            let names = Array(fields.dropFirst())
            let key = "\(lineNumber)|\(address)|\(names.joined(separator: ","))"
            result.append(HostsEntry(id: key, address: address, names: names, lineNumber: lineNumber))
        }
        return result
    }
}

enum ResolverFileParser {
    static func parse(domain: String, text: String) -> ResolverFile {
        var nameservers: [String] = []
        var searchDomains: [String] = []
        var port: Int?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let body =
                rawLine.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            let fields = body.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let directive = fields.first else { continue }
            switch directive {
            case "nameserver":
                if fields.count >= 2 { nameservers.append(fields[1]) }
            case "search":
                searchDomains.append(contentsOf: fields.dropFirst())
            case "port":
                if fields.count >= 2 { port = Int(fields[1]) }
            default:
                break
            }
        }
        return ResolverFile(
            id: domain.isEmpty ? "resolver" : domain, domain: domain, nameservers: nameservers,
            searchDomains: searchDomains, port: port)
    }
}

enum SearchDomainParser {
    /// Reads `search domain[N] : ...` lines from `scutil --dns`.
    static func parse(_ text: String) -> [String] {
        var result: [String] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("search domain"), let colon = line.firstIndex(of: ":") else { continue }
            let values = line[line.index(after: colon)...].split(whereSeparator: {
                $0 == " " || $0 == "\t"
            })
            for value in values {
                let domain = String(value)
                if !domain.isEmpty && !result.contains(domain) { result.append(domain) }
            }
        }
        return result
    }
}

struct ResolutionOverridesFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case hostsUnreadable
        case hostsCustom
        case hostsAppleNames
        case hostsLocalNames
        case resolverUnreadable
        case resolverFile
        case searchDomainLocal
        case noOverrides
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct ResolutionOverridesReport: Equatable, Sendable {
    let generatedAt: Date
    let hostsEntries: [HostsEntry]
    let hostsReadable: Bool
    /// `nil` when `/etc/resolver` could not be read.
    let resolverFiles: [ResolverFile]?
    let searchDomains: [String]
    let findings: [ResolutionOverridesFinding]

    var caveat: String {
        String(
            localized:
                "Reads /etc/hosts, /etc/resolver and the search domains from scutil --dns. It does not query DNS, does not change the cache and does not show answers from a DNS proxy or a configuration profile."
        )
    }
}

enum ResolutionOverridesAnalyzer {
    static func report(
        hostsEntries: [HostsEntry],
        hostsReadable: Bool,
        resolverFiles: [ResolverFile]?,
        searchDomains: [String],
        at now: Date = Date()
    ) -> ResolutionOverridesReport {
        var findings: [ResolutionOverridesFinding] = []
        let resolverLabel =
            resolverFiles.map { String($0.count) } ?? String(localized: "not determined")
        let summary = String(
            format: String(
                localized:
                    "Hosts file entries: %d. Resolver override files: %@. Search domains: %d."),
            hostsEntries.count, resolverLabel, searchDomains.count)
        findings.append(ResolutionOverridesFinding(kind: .summary, text: summary))

        if !hostsReadable {
            findings.append(
                ResolutionOverridesFinding(
                    kind: .hostsUnreadable,
                    text: String(
                        localized:
                            "The hosts file could not be read. Overrides from /etc/hosts are not determined; this is not a finding that the file is empty."
                    )))
        }

        if hostsReadable && !hostsEntries.isEmpty {
            findings.append(
                ResolutionOverridesFinding(
                    kind: .hostsCustom,
                    text: String(
                        format: String(
                            localized:
                                "The hosts file has %d active entries. Entries in /etc/hosts are checked before DNS; blocklists, privacy tools and local development setups add them."
                        ),
                        hostsEntries.count)))

            let appleNames = uniqueNames(in: hostsEntries.filter(\.hasAppleName))
            if !appleNames.isEmpty {
                let shown = appleNames.prefix(6).joined(separator: ", ")
                let more =
                    appleNames.count > 6
                    ? " " + String(format: String(localized: "and %d more"), appleNames.count - 6)
                    : ""
                findings.append(
                    ResolutionOverridesFinding(
                        kind: .hostsAppleNames,
                        text: String(
                            format: String(
                                localized:
                                    "The hosts file overrides %d Apple name(s): %@%@. This can block software updates, OCSP checks or iCloud; check that a blocklist you installed does this on purpose."
                            ), appleNames.count, shown, more)))
            }

            let localNames = uniqueNames(in: hostsEntries.filter(\.hasLocalName))
            if !localNames.isEmpty {
                findings.append(
                    ResolutionOverridesFinding(
                        kind: .hostsLocalNames,
                        text: String(
                            format: String(
                                localized:
                                    "The hosts file overrides .local names: %@. Entries in /etc/hosts win over mDNS, so these names no longer come from the local network."
                            ), localNames.prefix(6).joined(separator: ", "))))
            }
        }

        if let resolverFiles {
            if resolverFiles.isEmpty {
                // No per-domain overrides; the summary already shows zero.
            } else {
                for file in resolverFiles {
                    let servers =
                        file.nameservers.isEmpty
                        ? String(localized: "not determined")
                        : file.nameservers.joined(separator: ", ")
                    findings.append(
                        ResolutionOverridesFinding(
                            kind: .resolverFile,
                            text: String(
                                format: String(
                                    localized:
                                        "Resolver file %@ sends this domain to: %@. Only this domain uses it."),
                                file.domain, servers)))
                }
            }
        } else {
            findings.append(
                ResolutionOverridesFinding(
                    kind: .resolverUnreadable,
                    text: String(
                        localized:
                            "The /etc/resolver directory could not be read; per-domain resolver overrides are not determined."
                    )))
        }

        let hasLocalSearch = searchDomains.contains { $0.lowercased() == "local" }
        if hasLocalSearch {
            findings.append(
                ResolutionOverridesFinding(
                    kind: .searchDomainLocal,
                    text: String(
                        localized:
                            "The search domain list contains local. A search domain of local sends short names to mDNS and can stop corporate .local names from resolving by unicast DNS."
                    )))
        }

        let noOverrides =
            hostsReadable && hostsEntries.isEmpty && (resolverFiles?.isEmpty ?? false) && !hasLocalSearch
        if noOverrides {
            findings.append(
                ResolutionOverridesFinding(
                    kind: .noOverrides,
                    text: String(
                        localized:
                            "No custom host entries, resolver override files or local search domain were found."
                    )))
        }

        return ResolutionOverridesReport(
            generatedAt: now, hostsEntries: hostsEntries, hostsReadable: hostsReadable,
            resolverFiles: resolverFiles, searchDomains: searchDomains, findings: findings)
    }

    private static func uniqueNames(in entries: [HostsEntry]) -> [String] {
        var result: [String] = []
        for entry in entries {
            for name in entry.names {
                let lower = name.lowercased()
                let matches: Bool
                switch entry {
                case _ where entry.hasAppleName:
                    matches =
                        lower == "apple.com" || lower.hasSuffix(".apple.com") || lower == "icloud.com"
                        || lower.hasSuffix(".icloud.com")
                default:
                    matches = lower.hasSuffix(".local")
                }
                if matches && !result.contains(lower) { result.append(lower) }
            }
        }
        return result
    }
}
