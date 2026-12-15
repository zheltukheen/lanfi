import Foundation
import Network
import LanFiCore

/// One connection, one length-prefixed DNS message and one answer.
///
/// DoT and DoQ differ only in how the connection is configured (TLS over TCP
/// versus QUIC) and in the sentence shown when the peer closes early, so the
/// state machine — ready, send, receive, timeout, finish exactly once — lives
/// here instead of in two copies that could drift apart.
final class DNSStreamExchange: @unchecked Sendable {
    private let framed: Data
    private let closedMessage: String
    private let completion: (Result<Data, Error>) -> Void
    private let connection: NWConnection
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var buffer = Data()
    private var finished = false

    init(
        framed: Data,
        host: String,
        port: UInt16,
        parameters: NWParameters,
        queueLabel: String,
        closedMessage: String,
        timeout: TimeInterval,
        completion: @escaping (Result<Data, Error>) -> Void
    ) {
        self.framed = framed
        self.closedMessage = closedMessage
        self.completion = completion
        self.queue = DispatchQueue(label: queueLabel)
        self.connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port) ?? 853,
            using: parameters)

        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.finish(.failure(DNSClientError.timeout))
        }
    }

    func start() {
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                self.send()
            case .failed(let error):
                self.finish(.failure(DNSClientError.socket(error.localizedDescription)))
            case .cancelled:
                self.finish(.failure(DNSClientError.timeout))
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func send() {
        connection.send(
            content: framed,
            completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                if let error {
                    self.finish(.failure(DNSClientError.socket(error.localizedDescription)))
                } else {
                    self.receive()
                }
            })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_535) {
            [weak self] data, _, isComplete, error in
            guard let self else { return }
            self.lock.lock()
            if let data { self.buffer.append(data) }
            let frame = DoTFraming.takeFrame(from: &self.buffer)
            self.lock.unlock()

            if let frame {
                self.finish(.success(frame))
                return
            }
            if let error {
                self.finish(.failure(DNSClientError.socket(error.localizedDescription)))
                return
            }
            if isComplete {
                self.finish(.failure(DNSClientError.invalidResponse(self.closedMessage)))
                return
            }
            self.receive()
        }
    }

    private func finish(_ result: Result<Data, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        // Breaks the connection <-> handler cycle so the exchange can deallocate.
        connection.stateUpdateHandler = nil
        connection.cancel()
        completion(result)
    }
}

/// The host/port half of a resolver's `custom(_:)` parser. DoT accepts
/// `tls://`, DoQ `quic://`; the rest of the text — host, optional `:port`,
/// rejection of an empty name or one starting with a dash — is the same rule.
enum DNSResolverAddressParser {
    static func hostAndPort(_ text: String, scheme: String) -> (host: String, port: UInt16)? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(scheme) { trimmed.removeFirst(scheme.count) }
        guard !trimmed.isEmpty else { return nil }
        var host = trimmed
        var port: UInt16 = 853
        if let colon = trimmed.lastIndex(of: ":"),
            trimmed[trimmed.index(after: colon)...].allSatisfy(\.isNumber)
        {
            host = String(trimmed[..<colon])
            guard let parsed = UInt16(trimmed[trimmed.index(after: colon)...]), parsed > 0 else {
                return nil
            }
            port = parsed
        }
        guard !host.isEmpty, !host.hasPrefix("-") else { return nil }
        return (host, port)
    }
}

/// The query, framing, parse and timing half that DoT and DoQ repeated
/// verbatim; only the transport closure differs per protocol.
enum DNSStreamLookup {
    static func answer(
        host: String, type: DNSRecordType, resolverName: String, timeout: TimeInterval,
        exchange: (Data) async throws -> Data
    ) async throws -> DNSLookupResult {
        let identifier = UInt16.random(in: UInt16.min...UInt16.max)
        let query = try DNSMessage.query(name: host, type: type, id: identifier)
        let started = Date()
        let data = try await exchange(DoTFraming.frame(query))
        let response = try DNSMessage.parseResponse(data, expecting: identifier)
        if response.truncated { throw DNSClientError.truncated }
        return DNSLookupResult(
            host: host, resolver: resolverName, records: response.records,
            milliseconds: Int(Date().timeIntervalSince(started) * 1000))
    }
}
