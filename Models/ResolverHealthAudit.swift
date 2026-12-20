import Foundation

struct ScutilDNSResolverBlock: Identifiable, Equatable, Sendable {
    let id: String
    let isScoped: Bool
    let domain: String?
    let nameservers: [String]
    let searchDomains: [String]
    let order: Int?
    let reachValue: UInt32?
    let reachText: String
    let interfaceName: String?
    let isMDNS: Bool
    let isSupplemental: Bool
}

enum ScutilDNSParser {
    /// Parses `scutil --dns` into resolver blocks. Numbering restarts in the
    /// scoped section, so the id carries the section.
    static func parse(_ text: String) -> [ScutilDNSResolverBlock] {
        var result: [ScutilDNSResolverBlock] = []
        var isScoped = false
        var index = 0
        var domain: String?
        var nameservers: [String] = []
        var searchDomains: [String] = []
        var order: Int?
        var reachValue: UInt32?
        var reachText = ""
        var interfaceName: String?
        var isMDNS = false
        var isSupplemental = false
        var inBlock = false

        func flush() {
            guard inBlock else { return }
            let id = "\(isScoped ? "scoped" : "main")-\(index)"
            result.append(
                ScutilDNSResolverBlock(
                    id: id, isScoped: isScoped, domain: domain, nameservers: nameservers,
                    searchDomains: searchDomains, order: order, reachValue: reachValue,
                    reachText: reachText, interfaceName: interfaceName, isMDNS: isMDNS,
                    isSupplemental: isSupplemental))
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("DNS configuration") {
                flush()
                inBlock = false
                isScoped = line.contains("scoped")
                index = 0
                continue
            }
            if line.hasPrefix("resolver #") {
                flush()
                index = Int(line.dropFirst("resolver #".count)) ?? 0
                inBlock = true
                domain = nil
                nameservers = []
                searchDomains = []
                order = nil
                reachValue = nil
                reachText = ""
                interfaceName = nil
                isMDNS = false
                isSupplemental = false
                continue
            }
            guard inBlock, let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if key.hasPrefix("nameserver") {
                if !value.isEmpty { nameservers.append(value) }
            } else if key.hasPrefix("search domain") {
                if !value.isEmpty { searchDomains.append(value) }
            } else if key == "domain" {
                domain = value
            } else if key == "order" {
                order = Int(value)
            } else if key == "reach" {
                reachText = value
                if let hex = IfconfigParser.firstCapture(in: value, pattern: #"0x([0-9A-Fa-f]+)"#) {
                    reachValue = UInt32(hex, radix: 16)
                }
            } else if key == "if_index" {
                interfaceName = IfconfigParser.firstCapture(in: value, pattern: #"\(([^)]+)\)"#)
            } else if key == "options" {
                isMDNS = value.lowercased().contains("mdns")
            } else if key == "flags" {
                isSupplemental = value.contains("Supplemental")
            }
        }
        flush()
        return result
    }
}

struct ResolverHealthFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case unreadable
        case notReachable
        case duplicateServer
        case orderTie
        case noDefaultResolver
        case interfaceWithoutResolver
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct ResolverHealthReport: Equatable, Sendable {
    let generatedAt: Date
    let blocks: [ScutilDNSResolverBlock]
    let defaultInterface: String?
    let readable: Bool
    let findings: [ResolverHealthFinding]

    var scopedCount: Int { blocks.filter(\.isScoped).count }
    var uniqueNameservers: [String] {
        var seen: [String] = []
        for block in blocks {
            for server in block.nameservers where !seen.contains(server) { seen.append(server) }
        }
        return seen
    }
    var searchDomainCount: Int {
        var seen: [String] = []
        for block in blocks {
            for domain in block.searchDomains where !seen.contains(domain) { seen.append(domain) }
        }
        return seen.count
    }

    var caveat: String {
        String(
            localized:
                "Reads scutil --dns and the default route. It is a configuration snapshot, not a query log; it does not show which resolver answered or whether queries are encrypted."
        )
    }
}

enum ResolverHealthAnalyzer {
    static func report(
        blocks: [ScutilDNSResolverBlock]?,
        defaultInterface: String?,
        at now: Date = Date()
    ) -> ResolverHealthReport {
        guard let blocks else {
            return ResolverHealthReport(
                generatedAt: now, blocks: [], defaultInterface: defaultInterface, readable: false,
                findings: [
                    ResolverHealthFinding(
                        kind: .unreadable,
                        text: String(
                            localized:
                                "Resolver configuration could not be read from scutil --dns. This is not a finding that no resolver is configured."
                        ))
                ])
        }

        var findings: [ResolverHealthFinding] = []
        var uniqueServers: [String] = []
        for block in blocks {
            for server in block.nameservers where !uniqueServers.contains(server) {
                uniqueServers.append(server)
            }
        }
        var uniqueSearch: [String] = []
        for block in blocks {
            for domain in block.searchDomains where !uniqueSearch.contains(domain) {
                uniqueSearch.append(domain)
            }
        }

        findings.append(
            ResolverHealthFinding(
                kind: .summary,
                text: String(
                    format: String(
                        localized:
                            "Resolvers: %d (%d scoped). Unique nameservers: %d. Search domains: %d."),
                    blocks.count, blocks.filter(\.isScoped).count, uniqueServers.count,
                    uniqueSearch.count)))

        for block in blocks where !block.nameservers.isEmpty {
            if block.reachValue == 0 {
                let label = block.domain ?? String(localized: "default")
                findings.append(
                    ResolverHealthFinding(
                        kind: .notReachable,
                        text: String(
                            format: String(
                                localized:
                                    "Resolver %@ lists nameserver %@ but is marked Not Reachable."
                            ), label, block.nameservers.joined(separator: ", "))))
            }
        }

        var serverBlocks: [String: [String]] = [:]
        for block in blocks {
            for server in block.nameservers {
                serverBlocks[server, default: []].append(block.id)
            }
        }
        var duplicates: [(server: String, count: Int)] = []
        for (server, ids) in serverBlocks where ids.count > 1 {
            duplicates.append((server, ids.count))
        }
        duplicates.sort { $0.server < $1.server }
        for duplicate in duplicates.prefix(4) {
            findings.append(
                ResolverHealthFinding(
                    kind: .duplicateServer,
                    text: String(
                        format: String(
                            localized:
                                "Nameserver %@ appears in %d resolvers. This is common for dual-stack or VPN setups and is not a fault by itself."
                        ), duplicate.server, duplicate.count)))
        }
        if duplicates.count > 4 {
            findings.append(
                ResolverHealthFinding(
                    kind: .duplicateServer,
                    text: String(
                        format: String(localized: "and %d more"), duplicates.count - 4)))
        }

        var orderGroups: [String: Int] = [:]
        var reportedTies = Set<String>()
        for block in blocks {
            guard let order = block.order else { continue }
            let key = "\(block.domain ?? "")|\(block.isScoped)|\(order)"
            orderGroups[key, default: 0] += 1
        }
        for block in blocks {
            guard let order = block.order else { continue }
            let key = "\(block.domain ?? "")|\(block.isScoped)|\(order)"
            guard orderGroups[key, default: 0] > 1, reportedTies.insert(key).inserted else {
                continue
            }
            let label = block.domain ?? String(localized: "default")
            findings.append(
                ResolverHealthFinding(
                    kind: .orderTie,
                    text: String(
                        format: String(
                            localized:
                                "Two resolvers for %@ share search order %d; the tie is not ordered."
                        ), label, order)))
        }

        let hasDefault = blocks.contains { !$0.isScoped && $0.domain == nil && !$0.isMDNS }
        if !hasDefault {
            findings.append(
                ResolverHealthFinding(
                    kind: .noDefaultResolver,
                    text: String(
                        localized:
                            "No default resolver was found in scutil --dns; only domain-specific resolvers are listed."
                    )))
        }

        if let defaultInterface,
            !blocks.contains(where: { $0.interfaceName == defaultInterface })
        {
            findings.append(
                ResolverHealthFinding(
                    kind: .interfaceWithoutResolver,
                    text: String(
                        format: String(
                            localized:
                                "The default interface %@ has no resolver listed in scutil --dns."
                        ), defaultInterface)))
        }

        return ResolverHealthReport(
            generatedAt: now, blocks: blocks, defaultInterface: defaultInterface, readable: true,
            findings: findings)
    }
}
