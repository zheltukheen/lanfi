import Foundation

// MARK: - DNS

public enum DNSRecordType: UInt16, CaseIterable, Identifiable, Sendable {
    case a = 1
    case ns = 2
    case cname = 5
    case soa = 6
    case ptr = 12
    case mx = 15
    case txt = 16
    case aaaa = 28
    case srv = 33
    case caa = 257

    public var id: UInt16 { rawValue }
}

public struct DNSRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let type: DNSRecordType
    public let ttl: UInt32
    public let priority: UInt16?
    public let value: String

    public init(
        id: UUID = UUID(),
        name: String,
        type: DNSRecordType,
        ttl: UInt32,
        priority: UInt16? = nil,
        value: String
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.ttl = ttl
        self.priority = priority
        self.value = value
    }
}

public struct DNSLookupResult: Equatable, Sendable {
    public let host: String
    public let resolver: String
    public let records: [DNSRecord]
    public let milliseconds: Int

    public init(host: String, resolver: String, records: [DNSRecord], milliseconds: Int) {
        self.host = host
        self.resolver = resolver
        self.records = records
        self.milliseconds = milliseconds
    }
}

public struct DNSResolver: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let address: String?

    public init(id: String, name: String, address: String?) {
        self.id = id
        self.name = name
        self.address = address
    }

    public static let system = DNSResolver(id: "system", name: "System", address: nil)
    public static let cloudflare = DNSResolver(id: "cloudflare", name: "Cloudflare", address: "1.1.1.1")
    public static let google = DNSResolver(id: "google", name: "Google", address: "8.8.8.8")

    public static let builtIn: [DNSResolver] = [.system, .cloudflare, .google]

    public static func custom(_ address: String) -> DNSResolver? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return DNSResolver(id: "custom:\(trimmed)", name: trimmed, address: trimmed)
    }
}

// MARK: - Certificates

public struct TLSCertificate: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let subject: String
    public let issuer: String
    public let notBefore: Date?
    public let notAfter: Date?

    public init(
        id: UUID = UUID(),
        subject: String,
        issuer: String,
        notBefore: Date?,
        notAfter: Date?
    ) {
        self.id = id
        self.subject = subject
        self.issuer = issuer
        self.notBefore = notBefore
        self.notAfter = notAfter
    }
}

/// Why the trust evaluation did not accept the chain. Kept apart from the
/// transport errors so an expired, not-yet-valid, mismatched or incomplete
/// chain is named instead of hiding behind one "untrusted" label.
public enum TLSCertificateFailure: String, Equatable, Sendable {
    case expired
    case notYetValid
    case hostnameMismatch
    case untrustedChain
}

public struct TLSCertificateReport: Equatable, Sendable {
    public let host: String
    public let port: UInt16
    public let certificates: [TLSCertificate]
    public let trusted: Bool
    public let checkedAt: Date
    public let failure: TLSCertificateFailure?

    public init(
        host: String, port: UInt16, certificates: [TLSCertificate], trusted: Bool,
        checkedAt: Date, failure: TLSCertificateFailure? = nil
    ) {
        self.host = host
        self.port = port
        self.certificates = certificates
        self.trusted = trusted
        self.checkedAt = checkedAt
        self.failure = failure
    }

    public var leaf: TLSCertificate? { certificates.first }

    public var daysRemaining: Int? {
        guard let notAfter = leaf?.notAfter else { return nil }
        return Calendar(identifier: .gregorian).dateComponents(
            [.day], from: checkedAt, to: notAfter
        ).day
    }

    public var expired: Bool {
        if let notAfter = leaf?.notAfter { return notAfter < checkedAt }
        return failure == .expired
    }

    public var notYetValid: Bool {
        if let notBefore = leaf?.notBefore { return notBefore > checkedAt }
        return failure == .notYetValid
    }

    public var expiresSoon: Bool { (daysRemaining ?? .max) <= 30 }
}

// MARK: - Ports

public enum PortState: String, CaseIterable, Sendable {
    case open
    case closed
    case filtered
}

public struct PortScanResult: Identifiable, Equatable, Sendable {
    public let port: UInt16
    public let service: String?
    public let state: PortState
    public let responseMilliseconds: Double?
    public let detail: String?

    public var id: UInt16 { port }

    public init(
        port: UInt16,
        service: String? = nil,
        state: PortState,
        responseMilliseconds: Double? = nil,
        detail: String? = nil
    ) {
        self.port = port
        self.service = service
        self.state = state
        self.responseMilliseconds = responseMilliseconds
        self.detail = detail
    }
}
