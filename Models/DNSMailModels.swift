import Foundation

enum DNSLookupTab: String, CaseIterable, Identifiable, Sendable {
    case records, mail

    var id: String { rawValue }

    var title: String {
        switch self {
        case .records: return String(localized: "Records")
        case .mail: return String(localized: "Mail")
        }
    }
}

/// One navigation level for DNS. Preserve the propagation alias for saved
/// destinations, while the remaining screens use DNS Lookup subroutes.
enum DNSSection: String, CaseIterable {
    case records, mail, propagation, benchmark, resolver

    init(visit: ToolVisit) {
        if visit.tool == .dnsPropagation {
            self = .propagation
        } else if visit.subroute == "reports" {
            self = .mail
        } else if let raw = visit.subroute, let section = DNSSection(rawValue: raw), section != .propagation {
            self = section
        } else {
            self = .records
        }
    }

    var visit: ToolVisit {
        switch self {
        case .records: return ToolVisit(tool: .dnsLookup)
        case .propagation: return ToolVisit(tool: .dnsPropagation)
        default: return ToolVisit(tool: .dnsLookup, subroute: rawValue)
        }
    }

    var lookupTab: DNSLookupTab? { DNSLookupTab(rawValue: rawValue) }
}

struct DMARCPolicy: Equatable, Sendable {
    let raw: String
    let policy: String
    let rua: String?
    let ruf: String?
}

struct DKIMRecord: Identifiable, Equatable, Sendable {
    let selector: String
    let value: String

    var id: String { selector }
}

struct DNSMailReport: Equatable, Sendable {
    let domain: String
    let mx: [String]
    let spf: String?
    let dmarc: DMARCPolicy?
    let dkim: [DKIMRecord]
    let issues: [String]

    var hasMX: Bool { !mx.isEmpty }
    var hasSPF: Bool { spf != nil }
    var hasDMARC: Bool { dmarc != nil }
    var hasDKIM: Bool { !dkim.isEmpty }

    var passedChecks: Int {
        [hasMX, hasSPF, hasDMARC, hasDKIM].filter { $0 }.count
    }
}

enum DNSMailAnalyzer {
    static func analyze(
        domain: String,
        mx: [String],
        txt: [String],
        dmarc: [String],
        dkim: [String: [String]]
    ) -> DNSMailReport {
        let spfValues = txt.filter {
            $0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("v=spf1")
        }
        let dmarcValue = dmarc.first {
            $0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("v=dmarc1")
        }
        let policy = dmarcValue.map(parseDMARC)
        let dkimRecords = dkim.keys.sorted().compactMap { selector -> DKIMRecord? in
            guard
                let value = dkim[selector]?.first(where: {
                    $0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("v=dkim1")
                })
            else { return nil }
            return DKIMRecord(selector: selector, value: value)
        }

        var issues: [String] = []
        if mx.isEmpty {
            issues.append(String(localized: "No MX records: this domain cannot receive mail."))
        }
        if spfValues.isEmpty {
            issues.append(String(localized: "No SPF record: receivers cannot tell which servers may send mail."))
        }
        if dmarcValue == nil {
            issues.append(String(localized: "No DMARC record: receivers have no policy for failing mail."))
        } else if policy?.policy == "none" {
            issues.append(String(localized: "DMARC is p=none: reports only, failing mail is not blocked."))
        }
        if dkimRecords.isEmpty {
            issues.append(String(localized: "No DKIM key found at the common selectors."))
        }

        return DNSMailReport(
            domain: domain,
            mx: mx,
            spf: spfValues.first,
            dmarc: policy,
            dkim: dkimRecords,
            issues: issues
        )
    }

    private static func parseDMARC(_ value: String) -> DMARCPolicy {
        var tags: [String: String] = [:]
        for part in value.split(separator: ";") {
            let pieces = part.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard pieces.count == 2 else { continue }
            tags[pieces[0].lowercased()] = pieces[1]
        }
        return DMARCPolicy(
            raw: value,
            policy: tags["p"]?.lowercased() ?? "none",
            rua: tags["rua"],
            ruf: tags["ruf"]
        )
    }
}

/// The parts of a domain's mail posture that can change without the domain
/// going down: MX hosts, SPF, DMARC policy and DKIM selectors.
struct MailPosture: Codable, Equatable, Sendable {
    let mx: [String]
    let spf: String?
    let dmarcPolicy: String?
    let dkimSelectors: [String]

    init(report: DNSMailReport) {
        mx = report.mx.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.sorted()
        spf = report.spf?.trimmingCharacters(in: .whitespaces)
        dmarcPolicy = report.dmarc?.policy
        dkimSelectors = report.dkim.map(\.selector).sorted()
    }

    init(
        mx: [String], spf: String? = nil, dmarcPolicy: String? = nil,
        dkimSelectors: [String] = []
    ) {
        self.mx = mx
        self.spf = spf
        self.dmarcPolicy = dmarcPolicy
        self.dkimSelectors = dkimSelectors
    }
}

/// What changed between two mail checks, with a flag when the change weakens
/// the posture. A missing record, a removed key and a weaker DMARC policy are
/// regressions; an added record is not.
struct MailPostureChange: Equatable, Sendable {
    let lines: [String]
    let isRegression: Bool
}

enum MailPostureWatcher {
    static func compare(previous: MailPosture, current: MailPosture) -> MailPostureChange? {
        var lines: [String] = []
        var regression = false

        if previous.mx != current.mx {
            lines.append(String(localized: "MX hosts changed."))
            if current.mx.count < previous.mx.count { regression = true }
        }
        if previous.spf != current.spf {
            if previous.spf == nil {
                lines.append(String(localized: "SPF record appeared."))
            } else if current.spf == nil {
                lines.append(String(localized: "SPF record disappeared."))
                regression = true
            } else {
                lines.append(String(localized: "SPF record changed."))
            }
        }
        switch (previous.dmarcPolicy, current.dmarcPolicy) {
        case (nil, .some):
            lines.append(String(localized: "DMARC record appeared."))
        case (.some, nil):
            lines.append(String(localized: "DMARC record disappeared."))
            regression = true
        case let (.some(old), .some(new)) where old != new:
            lines.append(
                String(
                    format: String(localized: "DMARC policy changed from %@ to %@."), old, new))
            if policyRank(new) < policyRank(old) { regression = true }
        default:
            break
        }
        let removed = previous.dkimSelectors.filter { !current.dkimSelectors.contains($0) }
        let added = current.dkimSelectors.filter { !previous.dkimSelectors.contains($0) }
        for selector in removed {
            lines.append(String(format: String(localized: "DKIM key removed: %@"), selector))
        }
        if !removed.isEmpty { regression = true }
        for selector in added {
            lines.append(String(format: String(localized: "DKIM key added: %@"), selector))
        }
        guard !lines.isEmpty else { return nil }
        return MailPostureChange(lines: lines, isRegression: regression)
    }

    private static func policyRank(_ policy: String) -> Int {
        switch policy.lowercased() {
        case "reject": return 2
        case "quarantine": return 1
        default: return 0
        }
    }
}
