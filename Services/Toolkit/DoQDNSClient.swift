import Foundation
import Network
import LanFiCore

/// A DNS-over-QUIC resolver (RFC 9250). DoQ is the fourth transport in the
/// comparison because UDP/53 and TCP/853 can both be blocked by a network that
/// still allows QUIC on 853, and a QUIC handshake also proves the server's
/// certificate.
struct DoQResolver: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let name: String
    let host: String
    let port: UInt16

    init(id: String, name: String, host: String, port: UInt16 = 853) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }

    static let adGuard = DoQResolver(
        id: "doq-adguard", name: "AdGuard DoQ", host: "dns.adguard-dns.com")
    static let google = DoQResolver(id: "doq-google", name: "Google DoQ", host: "dns.google")

    static let builtIn: [DoQResolver] = [.adGuard, .google]

    /// Accepts `quic://dns.adguard-dns.com`, a bare `host` or `host:853`. QUIC
    /// has no separate scheme permission, so only the host and port are kept.
    static func custom(_ text: String) -> DoQResolver? {
        guard let (host, port) = DNSResolverAddressParser.hostAndPort(text, scheme: "quic://")
        else { return nil }
        return DoQResolver(id: "doq:\(host):\(port)", name: host, host: host, port: port)
    }
}

/// Resolves over DNS-over-QUIC. Each query opens one QUIC connection with the
/// `doq` ALPN, one bidirectional stream and one length-prefixed message; the
/// answer is parsed with the same `DNSMessage.parseResponse` the UDP path uses,
/// so a comparison still compares answers rather than encodings.
struct DoQDNSClient: Sendable {
    func lookup(
        host: String,
        type: DNSRecordType,
        resolver: DoQResolver,
        timeout: TimeInterval = 6
    ) async throws -> DNSLookupResult {
        // RFC 9250 §4.2 keeps the same two-octet length prefix DoT uses, so the
        // framing is shared instead of re-implemented.
        try await DNSStreamLookup.answer(
            host: host, type: type, resolverName: resolver.name, timeout: timeout
        ) { framed in
            try await Self.exchange(framed, resolver: resolver, timeout: timeout)
        }
    }

    private static func exchange(
        _ framed: Data, resolver: DoQResolver, timeout: TimeInterval
    ) async throws -> Data {
        let quic = NWProtocolQUIC.Options(alpn: ["doq"])
        // SNI must name the resolver even when the connection is made by
        // address, otherwise the certificate check has nothing to match.
        sec_protocol_options_set_tls_server_name(quic.securityProtocolOptions, resolver.host)
        let parameters = NWParameters(quic: quic)

        // The exchange must outlive this closure: its handlers hold it weakly,
        // so without a strong reference here it can be deallocated before the
        // handshake finishes and the continuation never resumes.
        var exchange: DNSStreamExchange?
        let data = try await withCheckedThrowingContinuation { continuation in
            let session = DNSStreamExchange(
                framed: framed,
                host: resolver.host,
                port: resolver.port,
                parameters: parameters,
                queueLabel: "ru.zheltukheen.LanFi.doq",
                closedMessage: "The DoQ server closed the stream.",
                timeout: timeout
            ) { result in
                continuation.resume(with: result)
            }
            exchange = session
            session.start()
        }
        _ = exchange
        return data
    }
}
