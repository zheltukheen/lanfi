import Foundation

enum DDRProbeResult: String, Equatable, Sendable {
    case advertised
    case notAdvertised
    case refused
    case notMeasurable
    case notQueried

    var label: String {
        switch self {
        case .advertised: return String(localized: "advertised")
        case .notAdvertised: return String(localized: "not advertised")
        case .refused: return String(localized: "refused")
        case .notMeasurable: return String(localized: "not determined")
        case .notQueried: return String(localized: "not queried")
        }
    }
}

enum DHCPEncryptedDNSParser {
    static func parse(_ packet: String) -> (advertised: Bool?, dnsServer: String?) {
        let trimmed = packet.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("** Error") else { return (nil, nil) }
        let advertised =
            trimmed.contains("encrypted_dns_server") || trimmed.contains("dns_dnr_data")
            ? true : false
        var server: String?
        if let range = trimmed.range(of: "domain_name_server") {
            let tail = trimmed[range.upperBound...]
            if let brace = tail.firstIndex(of: "{"), let close = tail[brace...].firstIndex(of: "}") {
                let inside = tail[tail.index(after: brace)..<close]
                server = inside.split(whereSeparator: { $0 == "," || $0 == " " }).first.map {
                    String($0).trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return (advertised, server?.isEmpty == true ? nil : server)
    }
}

enum DDRResponseParser {
    /// Parses `dig @server _dns.resolver.arpa TYPE64 +noall +comments +answer`.
    static func parse(_ output: String) -> DDRProbeResult {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notMeasurable }
        let lower = trimmed.lowercased()
        if lower.contains("connection timed out") || lower.contains("no servers could be reached")
            || lower.contains("communications error")
        {
            return .notMeasurable
        }
        let status = IfconfigParser.firstCapture(in: trimmed, pattern: #"status:\s*([A-Z]+)"#)
        let answerCount = IfconfigParser.firstCapture(in: trimmed, pattern: #"ANSWER:\s*(\d+)"#)
            .flatMap(Int.init)
        if status == "NXDOMAIN" { return .notAdvertised }
        if status == "REFUSED" || status == "SERVFAIL" { return .refused }
        guard status == "NOERROR", let answerCount else { return .notMeasurable }
        return answerCount > 0 ? .advertised : .notAdvertised
    }
}

enum LocalResolverProbe {
    /// First `en*` interface in the `Network interfaces:` line of `scutil --nwi`.
    static func physicalInterface(_ scutilOutput: String) -> String? {
        for rawLine in scutilOutput.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("Network interfaces:") else { continue }
            let tokens = line.dropFirst("Network interfaces:".count).split(separator: " ")
            return tokens.map(String.init).first { $0.hasPrefix("en") }
        }
        return nil
    }

    /// Returns the first loopback nameserver from `scutil --dns`, if any.
    static func loopbackNameserver(_ scutilDNS: String) -> String? {
        for rawLine in scutilDNS.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("nameserver"), let colon = line.firstIndex(of: ":") else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if value == "127.0.0.1" || value == "::1" { return value }
        }
        return nil
    }
}

struct EncryptedDNSFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case unreadable
        case dnrAdvertised
        case dnrNotAdvertised
        case ddrAdvertised
        case ddrNotAdvertised
        case ddrRefused
        case ddrNotMeasurable
        case noDNSServer
        case loopbackProxy
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct EncryptedDNSReport: Equatable, Sendable {
    let generatedAt: Date
    let interface: String?
    let dnrAdvertised: Bool?
    let dnsServer: String?
    let ddr: DDRProbeResult
    let loopbackNameserver: String?
    let findings: [EncryptedDNSFinding]

    var caveat: String {
        String(
            localized:
                "Reads the DHCP lease (option 162), queries the local resolver for _dns.resolver.arpa and reads scutil --dns. It does not prove that system queries are encrypted; scutil --dns does not show encrypted resolvers and a loopback nameserver can forward in plaintext."
        )
    }
}

enum EncryptedDNSAnalyzer {
    static func report(
        interface: String?,
        packet: String,
        dnsServer: String?,
        ddr: DDRProbeResult,
        loopbackNameserver: String?,
        at now: Date = Date()
    ) -> EncryptedDNSReport {
        let parsed = DHCPEncryptedDNSParser.parse(packet)
        let server = dnsServer ?? parsed.dnsServer
        var findings: [EncryptedDNSFinding] = []

        let optionLabel =
            parsed.advertised.map {
                $0 ? String(localized: "advertised") : String(localized: "not advertised")
            } ?? String(localized: "not determined")
        let ddrLabel = ddr == .notQueried && server == nil ? String(localized: "not queried") : ddr.label
        let summary = String(
            format: String(
                localized:
                    "DHCP interface: %@. DHCP option 162 (encrypted DNS): %@. DDR probe at %@: %@."),
            interface ?? String(localized: "not determined"), optionLabel,
            server ?? String(localized: "not determined"), ddrLabel)
        findings.append(EncryptedDNSFinding(kind: .summary, text: summary))

        if parsed.advertised == nil {
            findings.append(
                EncryptedDNSFinding(
                    kind: .unreadable,
                    text: String(
                        localized:
                            "The DHCP lease could not be read, so option 162 (encrypted DNS) is not determined."
                    )))
        } else if parsed.advertised == true {
            findings.append(
                EncryptedDNSFinding(
                    kind: .dnrAdvertised,
                    text: String(
                        localized:
                            "The DHCP lease advertises encrypted DNS (option 162, DNR). The lease states intent; it does not show that this Mac uses an encrypted resolver."
                    )))
        } else {
            findings.append(
                EncryptedDNSFinding(
                    kind: .dnrNotAdvertised,
                    text: String(
                        localized:
                            "The DHCP lease does not advertise encrypted DNS (option 162). A local DNS proxy or a configuration profile can still configure encrypted DNS."
                    )))
        }

        switch ddr {
        case .advertised:
            findings.append(
                EncryptedDNSFinding(
                    kind: .ddrAdvertised,
                    text: String(
                        format: String(
                            localized:
                                "The local resolver %@ answers _dns.resolver.arpa, so it advertises a designated encrypted resolver (DDR). This is self-reported; TLS validation and actual use are not checked."
                        ), server ?? "")))
        case .notAdvertised:
            findings.append(
                EncryptedDNSFinding(
                    kind: .ddrNotAdvertised,
                    text: String(
                        format: String(
                            localized:
                                "The local resolver %@ answered without a DDR record, so no designated encrypted resolver was found. A DNS configuration profile can still be present."
                        ), server ?? "")))
        case .refused:
            findings.append(
                EncryptedDNSFinding(
                    kind: .ddrRefused,
                    text: String(
                        format: String(
                            localized:
                                "The local resolver %@ refused the DDR query, so whether it advertises encrypted DNS is not determined."
                        ), server ?? "")))
        case .notMeasurable:
            findings.append(
                EncryptedDNSFinding(
                    kind: .ddrNotMeasurable,
                    text: String(
                        format: String(
                            localized:
                                "The DDR query to %@ did not get an answer before the deadline. UDP 53 may be blocked or the resolver unreachable; encrypted DNS is not determined."
                        ), server ?? "")))
        case .notQueried:
            findings.append(
                EncryptedDNSFinding(
                    kind: .noDNSServer,
                    text: String(
                        format: String(
                            localized:
                                "No DHCP DNS server could be read on %@, so the DDR query was not sent."
                        ), interface ?? String(localized: "not determined"))))
        }

        if let loopback = loopbackNameserver {
            findings.append(
                EncryptedDNSFinding(
                    kind: .loopbackProxy,
                    text: String(
                        format: String(
                            localized:
                                "A loopback nameserver (%@) is in use. A local DNS proxy or extension may be handling queries; this is not proof that upstream DNS is encrypted."
                        ), loopback)))
        }

        return EncryptedDNSReport(
            generatedAt: now, interface: interface, dnrAdvertised: parsed.advertised,
            dnsServer: server, ddr: ddr, loopbackNameserver: loopbackNameserver, findings: findings)
    }
}
