import Foundation
import LanFiCore

/// The part of the DNS screen a result belongs to. Copy and identity keep
/// these apart so a record answer, a comparison, mail authentication and the
/// posture report cannot be confused.
enum DNSResultScope: String, Equatable, Sendable {
    case lookup
    case comparison
    case mailAuthentication
    case mailReport
    case propagation
}

/// The question a DNS result belongs to: host, record type and resolver.
struct DNSRequestKey: Equatable, Sendable {
    let host: String
    let type: DNSRecordType
    let resolverID: String

    init(host: String, type: DNSRecordType, resolverID: String) {
        self.host = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.type = type
        self.resolverID = resolverID
    }

    func matches(host: String, type: DNSRecordType, resolverID: String) -> Bool {
        self.host == host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            && self.type == type && self.resolverID == resolverID
    }
}

/// One copyable document with its own scope and a line count the tests and the
/// UI can report without re-parsing the text.
struct DNSCopyDocument: Equatable, Sendable {
    let scope: DNSResultScope
    let lines: [String]

    var text: String { lines.joined(separator: "\n") }
    var lineCount: Int { lines.count }
}

/// Names the source of a lookup. System DNS data is labelled as the macOS
/// resolver path, not as a public resolver the user might have chosen.
enum DNSResolverSource {
    static let systemLabel = String(localized: "macOS system resolver (system DNS settings)")

    static func label(resolverID: String, fallbackName: String) -> String {
        resolverID == DNSResolver.system.id ? systemLabel : fallbackName
    }
}

/// Display helpers that never shorten a record. A long TXT or MX value is
/// available in full in the details section and in the copied answer.
enum DNSRecordPresentation {
    static let longValueThreshold = 80

    static func isLong(_ record: DNSRecord) -> Bool {
        record.value.count > longValueThreshold || record.name.count > longValueThreshold
    }

    static func recordLine(_ record: DNSRecord) -> String {
        let priority = record.priority.map(String.init) ?? "-"
        return [record.type.label, record.name, "\(record.ttl)", priority, record.value]
            .joined(separator: "\t")
    }

    static func isLongAnswer(_ entry: DNSComparisonEntry) -> Bool {
        entry.answerText.count > longValueThreshold || entry.failure != nil
    }

    static func transportDetail(_ entry: DNSComparisonEntry) -> String {
        let status: String
        if let failure = entry.failure {
            status = "! \(failure)"
        } else if entry.records.isEmpty {
            status = String(localized: "No records")
        } else {
            status = entry.answerText
        }
        return "\(entry.name)\t\(entry.transport.label)\t\(status)\t\(entry.milliseconds) ms"
    }
}

enum DNSLookupCopy {
    static func document(
        host: String, type: DNSRecordType, resolver: String, milliseconds: Int,
        records: [DNSRecord]
    ) -> DNSCopyDocument {
        var lines = [
            "LanFi DNS \(host) · \(type.label) · \(resolver) · \(milliseconds) ms", "",
        ]
        for record in records {
            lines.append(DNSRecordPresentation.recordLine(record))
        }
        return DNSCopyDocument(scope: .lookup, lines: lines)
    }
}

enum DNSMailCopy {
    static func document(report: DNSMailReport, scope: DNSResultScope) -> DNSCopyDocument {
        let isReport = scope == .mailReport
        var lines = [
            isReport
                ? "LanFi mail report \(report.domain)"
                : "LanFi mail authentication \(report.domain)",
            "",
            "MX: \(report.mx.joined(separator: ", "))",
            "SPF: \(report.spf ?? "missing")",
            "DMARC: \(report.dmarc?.raw ?? "missing")",
            "DKIM: \(report.dkim.map(\.selector).joined(separator: ", "))",
            "Checks: \(report.passedChecks)/4",
        ]
        if !report.issues.isEmpty {
            lines.append("")
            lines.append(contentsOf: report.issues.map { "! \($0)" })
        }
        return DNSCopyDocument(
            scope: isReport ? .mailReport : .mailAuthentication, lines: lines)
    }
}
