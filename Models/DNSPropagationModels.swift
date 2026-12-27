import Foundation
import LanFiCore

/// The three outcomes a resolver can give: an answer, an empty answer and a
/// failure. They are shown separately so an empty answer is not read as an error
/// and a timeout is not read as "no records".
enum DNSPropagationState: String, Equatable, Sendable {
    case answered
    case empty
    case failed

    var label: String {
        switch self {
        case .answered: return String(localized: "Answers")
        case .empty: return String(localized: "No records")
        case .failed: return String(localized: "Failed")
        }
    }
}

struct DNSPropagationProgress: Equatable, Sendable {
    let completed: Int
    let total: Int

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(completed) / Double(total))
    }
}

struct DNSPropagationResult: Identifiable, Equatable, Sendable {
    let resolver: DNSResolver
    let records: [DNSRecord]
    let milliseconds: Int
    let error: String?

    var id: String { resolver.id }

    var values: [String] { records.map(\.value) }

    var isSuccess: Bool { error == nil }

    var state: DNSPropagationState {
        if error != nil { return .failed }
        return records.isEmpty ? .empty : .answered
    }

    /// Propagation asks the public resolvers over plain DNS on port 53.
    var transportLabel: String { "UDP · 53" }

    var actualAnswerText: String {
        switch state {
        case .answered: return values.joined(separator: ", ")
        case .empty: return String(localized: "No records")
        case .failed: return error ?? String(localized: "Failed")
        }
    }

    /// One line with resolver, transport, state and the full answer.
    var detailLine: String {
        "\(resolver.name)\t\(resolver.address ?? "")\t\(transportLabel)\t\(state.label)\t\(actualAnswerText)"
    }
}

struct DNSPropagationSummary: Equatable, Sendable {
    let expected: String
    let results: [DNSPropagationResult]

    var expectedValue: String? {
        let trimmed = expected.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var successfulCount: Int { results.filter { $0.state == .answered }.count }
    var failedCount: Int { results.filter { $0.state == .failed }.count }
    var emptyCount: Int { results.filter { $0.state == .empty }.count }

    /// Every distinct actual answer across the resolvers that answered.
    var actualAnswers: [String] {
        var seen: [String] = []
        for result in results where result.state == .answered {
            for value in result.values
            where !seen.contains(where: {
                $0.caseInsensitiveCompare(value) == .orderedSame
            }) {
                seen.append(value)
            }
        }
        return seen.sorted()
    }

    var matchingCount: Int {
        guard !expected.isEmpty else { return 0 }
        return results.filter { result in
            result.isSuccess && result.values.contains { $0.caseInsensitiveCompare(expected) == .orderedSame }
        }.count
    }
    var allMatch: Bool {
        !expected.isEmpty && !results.isEmpty && matchingCount == results.count
    }
    var consistent: Bool {
        guard let first = results.first(where: \.isSuccess)?.values.sorted() else { return false }
        return results.filter(\.isSuccess).allSatisfy { $0.values.sorted() == first }
    }
}

enum DNSPropagationCopy {
    static func document(
        host: String, type: DNSRecordType, expected: String, results: [DNSPropagationResult]
    ) -> DNSCopyDocument {
        let summary = DNSPropagationSummary(expected: expected, results: results)
        var lines = ["LanFi DNS propagation \(host) · \(type.label)", ""]
        if let expectedValue = summary.expectedValue {
            lines.append("Expected: \(expectedValue)")
        }
        for result in results {
            let value: String
            switch result.state {
            case .answered: value = result.values.joined(separator: ", ")
            case .empty: value = String(localized: "No records")
            case .failed: value = "! \(result.error ?? "")"
            }
            lines.append(
                "\(result.resolver.name)\t\(result.resolver.address ?? "")\t\(result.transportLabel)\t\(result.state.label)\t\(value)"
            )
        }
        lines.append("")
        lines.append(
            "\(summary.successfulCount)/\(results.count) answered · \(summary.failedCount) failed · \(summary.emptyCount) empty"
        )
        return DNSCopyDocument(scope: .propagation, lines: lines)
    }
}

extension DNSResolver {
    static let propagation: [DNSResolver] = [
        .cloudflare,
        .google,
        DNSResolver(id: "quad9", name: "Quad9", address: "9.9.9.9"),
        DNSResolver(id: "opendns", name: "OpenDNS", address: "208.67.222.222"),
        DNSResolver(id: "level3", name: "Level3", address: "4.2.2.1"),
        DNSResolver(id: "cloudflare-alt", name: "Cloudflare 2", address: "1.0.0.1"),
    ]
}
