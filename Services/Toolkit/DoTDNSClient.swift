import Foundation
import Network
import LanFiCore

/// A DNS-over-TLS resolver (RFC 7858). DoT is the third transport in the
/// comparison because a network can rewrite port 53 while leaving 853 alone,
/// and a TLS answer also proves the server's certificate for that name.
struct DoTResolver: Identifiable, Equatable, Hashable, Sendable {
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

    static let cloudflare = DoTResolver(
        id: "dot-cloudflare", name: "Cloudflare DoT", host: "one.one.one.one")
    static let google = DoTResolver(id: "dot-google", name: "Google DoT", host: "dns.google")

    static let builtIn: [DoTResolver] = [.cloudflare, .google]

    /// Accepts `tls://dns.google`, `dns.google` or `dns.google:853`.
    static func custom(_ text: String) -> DoTResolver? {
        guard let (host, port) = DNSResolverAddressParser.hostAndPort(text, scheme: "tls://")
        else { return nil }
        return DoTResolver(id: "dot:\(host):\(port)", name: host, host: host, port: port)
    }
}

/// Length-prefixed framing shared by every DoT message: two bytes of size, then
/// the DNS wire format. Kept apart from the socket so partial reads are testable.
enum DoTFraming {
    static func frame(_ message: Data) -> Data {
        var framed = Data([UInt8(message.count >> 8), UInt8(message.count & 0xFF)])
        framed.append(message)
        return framed
    }

    /// Removes and returns one complete frame, or nil while it is still arriving.
    static func takeFrame(from buffer: inout Data) -> Data? {
        guard buffer.count >= 2 else { return nil }
        let bytes = [UInt8](buffer.prefix(2))
        let length = Int(bytes[0]) << 8 | Int(bytes[1])
        guard buffer.count >= 2 + length else { return nil }
        let start = buffer.index(buffer.startIndex, offsetBy: 2)
        let end = buffer.index(start, offsetBy: length)
        let frame = Data(buffer[start..<end])
        buffer.removeSubrange(buffer.startIndex..<end)
        return frame
    }
}

/// Resolves over DNS-over-TLS. The answer is parsed with the same
/// `DNSMessage.parseResponse` the UDP path uses, so a comparison compares
/// answers and not encodings.
struct DoTDNSClient: Sendable {
    func lookup(
        host: String,
        type: DNSRecordType,
        resolver: DoTResolver,
        timeout: TimeInterval = 6
    ) async throws -> DNSLookupResult {
        try await DNSStreamLookup.answer(
            host: host, type: type, resolverName: resolver.name, timeout: timeout
        ) { framed in
            try await Self.exchange(framed, resolver: resolver, timeout: timeout)
        }
    }

    private static func exchange(
        _ framed: Data, resolver: DoTResolver, timeout: TimeInterval
    ) async throws -> Data {
        let tls = NWProtocolTLS.Options()
        // SNI must name the resolver even when the connection is made by
        // address, otherwise the certificate check has nothing to match.
        sec_protocol_options_set_tls_server_name(tls.securityProtocolOptions, resolver.host)
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())

        // The exchange must outlive this closure: its own handlers hold it
        // weakly, so without a strong reference here it can be deallocated
        // before the handshake finishes and the continuation never resumes.
        var exchange: DNSStreamExchange?
        let data = try await withCheckedThrowingContinuation { continuation in
            let session = DNSStreamExchange(
                framed: framed,
                host: resolver.host,
                port: resolver.port,
                parameters: parameters,
                queueLabel: "ru.zheltukheen.LanFi.dot",
                closedMessage: "The DoT server closed the connection.",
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
