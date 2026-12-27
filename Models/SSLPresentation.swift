import Foundation
import LanFiCore

/// A failure of the inspection itself, kept apart from a certificate verdict.
enum SSLFailureKind: Equatable, Sendable {
    case timedOut
    case transport(String)

    var label: String {
        switch self {
        case .timedOut: return String(localized: "Timed out")
        case .transport: return String(localized: "Failed")
        }
    }
}

enum SSLStatusTone: Equatable, Sendable {
    case neutral
    case running
    case good
    case warning
    case bad
}

/// What the trust evaluation can say about the presented chain. Expired and
/// not-yet-valid are checked against the report's own `checkedAt`, so a fixture
/// does not depend on the current clock.
enum SSLCertificateDiagnosis: Equatable, Sendable {
    case trusted
    case expired(daysAgo: Int)
    case notYetValid
    case hostnameMismatch
    case untrustedChain
    case missingCertificate

    var title: String {
        switch self {
        case .trusted:
            return String(localized: "Certificate chain is trusted")
        case .expired(let daysAgo):
            return daysAgo <= 0
                ? String(localized: "Certificate has expired")
                : String(
                    format: String(localized: "Certificate expired %lld days ago."), daysAgo)
        case .notYetValid:
            return String(localized: "Certificate is not valid yet")
        case .hostnameMismatch:
            return String(localized: "Certificate name does not match the host")
        case .untrustedChain:
            return String(localized: "Certificate chain is not trusted")
        case .missingCertificate:
            return String(localized: "The server did not present a certificate chain.")
        }
    }

    var tone: SSLStatusTone {
        switch self {
        case .trusted: return .good
        case .expired, .notYetValid, .hostnameMismatch, .untrustedChain, .missingCertificate:
            return .bad
        }
    }
}

enum SSLCertificateRole: Equatable, Sendable {
    case leaf
    case intermediate
    case root

    var label: String {
        switch self {
        case .leaf: return String(localized: "Leaf")
        case .intermediate: return String(localized: "Intermediate")
        case .root: return String(localized: "Root")
        }
    }
}

struct SSLCertificateRow: Identifiable, Equatable, Sendable {
    let certificate: TLSCertificate
    let role: SSLCertificateRole
    var id: UUID { certificate.id }
}

/// Display rules for one TLS inspection: the actual endpoint, trust source,
/// check date, chain order leaf→root and the diagnosis that combines validity,
/// hostname and chain failures instead of letting a valid leaf hide them.
struct SSLReportPresentation: Equatable, Sendable {
    let report: TLSCertificateReport

    var endpoint: String {
        let host = report.host.contains(":") ? "[\(report.host)]" : report.host
        return "\(host):\(report.port)"
    }

    var trustSource: String { String(localized: "macOS SecTrust evaluation") }

    var checkedAtText: String {
        report.checkedAt.formatted(date: .abbreviated, time: .shortened)
    }

    var rows: [SSLCertificateRow] {
        let count = report.certificates.count
        return report.certificates.enumerated().map { index, certificate in
            let role: SSLCertificateRole
            if count <= 1 {
                role = .leaf
            } else if index == 0 {
                role = .leaf
            } else if index == count - 1 {
                role = .root
            } else {
                role = .intermediate
            }
            return SSLCertificateRow(certificate: certificate, role: role)
        }
    }

    var diagnosis: SSLCertificateDiagnosis {
        guard let leaf = report.certificates.first else {
            return .missingCertificate
        }
        if let notAfter = leaf.notAfter, notAfter < report.checkedAt {
            return .expired(
                daysAgo: max(0, -(report.daysRemaining ?? 0)))
        }
        if let notBefore = leaf.notBefore, notBefore > report.checkedAt {
            return .notYetValid
        }
        if let failure = report.failure {
            switch failure {
            case .expired:
                return .expired(daysAgo: max(0, -(report.daysRemaining ?? 1)))
            case .notYetValid:
                return .notYetValid
            case .hostnameMismatch:
                return .hostnameMismatch
            case .untrustedChain:
                return .untrustedChain
            }
        }
        return report.trusted ? .trusted : .untrustedChain
    }

    var hasUnknownIssuer: Bool {
        report.certificates.contains { certificate in
            let issuer = certificate.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
            return issuer.isEmpty || issuer.caseInsensitiveCompare("Unknown") == .orderedSame
                || issuer.caseInsensitiveCompare("Unknown issuer") == .orderedSame
        }
    }

    var statusText: String {
        switch diagnosis {
        case .trusted:
            if hasUnknownIssuer { return String(localized: "Trusted · issuer unknown") }
            if report.expiresSoon { return String(localized: "Trusted · expires soon") }
            return String(localized: "Trusted")
        case .expired:
            return String(localized: "Expired")
        case .notYetValid:
            return String(localized: "Not yet valid")
        case .hostnameMismatch:
            return String(localized: "Hostname mismatch")
        case .untrustedChain:
            return String(localized: "Untrusted")
        case .missingCertificate:
            return String(localized: "No certificate")
        }
    }

    var statusTone: SSLStatusTone {
        switch diagnosis {
        case .trusted:
            return (report.expiresSoon || hasUnknownIssuer) ? .warning : .good
        default:
            return diagnosis.tone
        }
    }

    var longCertificateRows: [SSLCertificateRow] {
        rows.filter {
            $0.certificate.subject.count > 80 || $0.certificate.issuer.count > 80
        }
    }
}

enum SSLFailurePresentation {
    static func classify(_ error: Error) -> SSLFailureKind {
        if let tls = error as? TLSCertificateError {
            switch tls {
            case .timedOut: return .timedOut
            case .noCertificates: return .transport(error.localizedDescription)
            }
        }
        if let url = error as? URLError {
            if url.code == .timedOut { return .timedOut }
            return .transport(url.localizedDescription)
        }
        return .transport(error.localizedDescription)
    }
}

struct SSLCopyDocument: Equatable, Sendable {
    let lines: [String]

    var text: String { lines.joined(separator: "\n") }
    var lineCount: Int { lines.count }
}

enum SSLCopy {
    static func document(for presentation: SSLReportPresentation) -> SSLCopyDocument {
        let report = presentation.report
        var lines = [
            "LanFi TLS \(presentation.endpoint)",
            "Trust source: \(presentation.trustSource)",
            "Checked: \(WhoisGeoIPCopy.timestamp(report.checkedAt))",
            "Diagnosis: \(presentation.diagnosis.title)",
            "Trusted: \(report.trusted)",
            "Status: \(presentation.statusText)",
        ]
        if presentation.hasUnknownIssuer {
            lines.append("Issuer: unknown")
        }
        lines.append("")
        for row in presentation.rows {
            let certificate = row.certificate
            lines.append(
                "\(row.role.label)\t\(certificate.subject)\t\(certificate.issuer)\t\(ToolkitDateCopy.date(certificate.notBefore))\t\(ToolkitDateCopy.date(certificate.notAfter))"
            )
        }
        return SSLCopyDocument(lines: lines)
    }
}

enum ToolkitDateCopy {
    static func date(_ value: Date?) -> String {
        guard let value else { return "—" }
        return WhoisGeoIPCopy.timestamp(value)
    }
}
