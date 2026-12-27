import Foundation
import LanFiCore

/// How a resolver was reached in a comparison run.
enum DNSComparisonTransport: String, Sendable {
    /// The macOS system resolver path (`getaddrinfo`), which reads the resolver
    /// configuration, search domains and caches the apps actually use.
    case system
    case udp
    case doh
    case dot
    case doq

    var label: String {
        switch self {
        case .system: return String(localized: "System")
        case .udp: return "UDP"
        case .doh: return "DoH"
        case .dot: return "DoT"
        case .doq: return "DoQ"
        }
    }

    /// The order the rows appear in: the system path first, then plain DNS, then
    /// the encrypted transports, so a run is easy to scan twice.
    var rank: Int {
        switch self {
        case .system: return -1
        case .udp: return 0
        case .doh: return 1
        case .dot: return 2
        case .doq: return 3
        }
    }
}

struct DNSComparisonEntry: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let transport: DNSComparisonTransport
    let records: [DNSRecord]
    let milliseconds: Int
    let failure: String?

    /// The answer as a set of values, so TTLs and record order do not make two
    /// identical answers look different.
    var answerValues: [String] { records.map(\.value).sorted() }
    var answerText: String {
        if let failure { return failure }
        return records.isEmpty ? "No records" : answerValues.joined(separator: ", ")
    }
}

/// One query sent to several resolvers over different transports.
struct DNSComparison: Equatable, Sendable {
    let host: String
    let type: DNSRecordType
    let entries: [DNSComparisonEntry]

    func matches(host: String, type: DNSRecordType) -> Bool {
        self.type == type && self.host.caseInsensitiveCompare(host) == .orderedSame
    }

    var answeredEntries: [DNSComparisonEntry] {
        entries.filter { $0.failure == nil }
    }

    /// True when two resolvers that both answered returned different values.
    /// A resolver that returned nothing at all still counts: an empty answer
    /// next to a populated one is exactly the hijack/rewrite case.
    var answersDisagree: Bool {
        Set(answeredEntries.map(\.answerValues)).count > 1
    }

    /// The case where raw DNS reaches an answer but the macOS resolver path does
    /// not: `dig` works while Safari and other apps fail. Only claimed when all
    /// raw raw resolvers agree, so a split-horizon answer is not blamed on the
    /// system resolver.
    var systemResolverFailsWhileRawAnswers: Bool {
        guard let system = entries.first(where: { $0.transport == .system }) else { return false }
        let raw = entries.filter {
            $0.transport != .system && $0.failure == nil && !$0.records.isEmpty
        }
        let rawAnswers = Set(raw.map(\.answerValues))
        guard rawAnswers.count == 1, let consensus = rawAnswers.first, !consensus.isEmpty else {
            return false
        }
        return system.failure != nil || system.answerValues != consensus
    }

    var failedCount: Int { entries.filter { $0.failure != nil }.count }

    /// Plain text for the Copy button and for pasting into a ticket. One row
    /// per resolver, failed resolvers kept and marked, then the verdict.
    var exportLines: [String] {
        var lines = ["LanFi DNS comparison \(host) · \(type.label)", ""]
        for entry in entries {
            if let failure = entry.failure {
                lines.append("\(entry.name)\t\(entry.transport.label)\t! \(failure)")
            } else {
                lines.append(
                    "\(entry.name)\t\(entry.transport.label)\t\(entry.answerText)\t\(entry.milliseconds) ms"
                )
            }
        }
        lines.append("")
        lines.append(summary)
        if failedCount > 0 {
            lines.append("\(failedCount) of \(entries.count) did not answer")
        }
        return lines
    }

    var exportText: String { exportLines.joined(separator: "\n") }

    var copyDocument: DNSCopyDocument {
        DNSCopyDocument(scope: .comparison, lines: exportLines)
    }

    var summary: String {
        if entries.isEmpty { return String(localized: "No resolvers were queried.") }
        if systemResolverFailsWhileRawAnswers {
            return String(
                localized:
                    "Raw DNS answers, but the macOS system resolver does not. Apps on this Mac may fail to resolve names."
            )
        }
        if answeredEntries.isEmpty { return String(localized: "No resolver answered.") }
        if answersDisagree { return String(localized: "Resolvers disagree on the answer.") }
        return String(localized: "All resolvers agree.")
    }
}
