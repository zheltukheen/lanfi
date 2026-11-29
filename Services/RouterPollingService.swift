import Darwin
import Foundation

/// Read-only SNMP v2c GET and GETNEXT with a strict timeout. The community
/// string is passed in memory for one request and is never written to disk or
/// Settings.
enum SNMPClient {
    enum ClientError: LocalizedError, Equatable {
        case invalidHost
        case invalidCommunity
        case invalidCredentials
        case timeout
        case malformedResponse

        var errorDescription: String? {
            switch self {
            case .invalidHost: return "Enter a router or NAS host name or address."
            case .invalidCommunity: return "Enter an SNMP community (often \"public\")."
            case .invalidCredentials:
                return
                    "The device rejected the SNMPv3 credentials. Check the user, the password and the security level."
            case .timeout: return "The device did not answer SNMP within the timeout."
            case .malformedResponse: return "The SNMP response could not be decoded."
            }
        }
    }

    static func get(
        host: String, community: String, oids: [String] = SNMPOID.standardCounters,
        timeout: TimeInterval = 2
    ) async throws -> [String: SNMPValue] {
        try await Task.detached(priority: .utility) {
            try run(host: host, community: community, oids: oids, timeout: timeout)
        }.value
    }

    /// Walks one OID subtree with GETNEXT.
    ///
    /// Stops at the end of the subtree, at an `endOfMibView`, when the agent
    /// stops advancing, or at `maxRows` — a table walk must never be able to
    /// run forever. A timeout in the middle of a table returns the rows that
    /// did arrive, but a walk that never answered throws.
    static func walk(
        host: String, community: String, root: String, maxRows: Int = 500,
        timeout: TimeInterval = 2
    ) async throws -> [(oid: String, value: SNMPValue)] {
        try await Task.detached(priority: .utility) {
            try runWalk(
                host: host, community: community, root: root, maxRows: maxRows,
                timeout: timeout)
        }.value
    }

    static func run(
        host: String, community: String, oids: [String], timeout: TimeInterval
    ) throws -> [String: SNMPValue] {
        let request = SNMPBER.getRequest(community: community, oids: oids)
        let (descriptor, destination) = try connection(host: host, community: community)
        defer { close(descriptor) }
        let bytes = try exchange(
            descriptor: descriptor, destination: destination, request: request, timeout: timeout)
        let decoded = SNMPBER.parseResponse(bytes)
        guard !decoded.isEmpty else { throw ClientError.malformedResponse }
        return decoded
    }

    static func runWalk(
        host: String, community: String, root: String, maxRows: Int, timeout: TimeInterval
    ) throws -> [(oid: String, value: SNMPValue)] {
        let (descriptor, destination) = try connection(host: host, community: community)
        defer { close(descriptor) }

        var rows: [(oid: String, value: SNMPValue)] = []
        var cursor = root
        while rows.count < max(1, maxRows) {
            let request = SNMPBER.getNextRequest(community: community, oids: [cursor])
            let bytes: [UInt8]
            do {
                bytes = try exchange(
                    descriptor: descriptor, destination: destination, request: request,
                    timeout: timeout)
            } catch {
                if rows.isEmpty { throw error }
                break
            }
            guard let binding = SNMPBER.parseVarBinds(bytes).first else { break }
            if case .endOfMibView = binding.value { break }
            // The agent answered something outside the subtree, so the table
            // ended; another request would only repeat this answer.
            guard binding.oid.hasPrefix(root + ".") else { break }
            guard binding.oid != cursor else { break }
            rows.append(binding)
            cursor = binding.oid
        }
        return rows
    }

    // MARK: - SNMPv3 (USM)

    /// Engine state learned from the device's discovery Report.
    private struct V3Session {
        var engineID: [UInt8]
        var engineBoots: Int
        var engineTime: Int
        var discoveredAt: Date
        var messageID: Int
        var salt: UInt64
    }

    /// One SNMPv3 GET of the given OIDs.
    static func get(
        host: String, credentials: SNMPv3Credentials, oids: [String] = SNMPOID.standardCounters,
        timeout: TimeInterval = 2
    ) async throws -> [String: SNMPValue] {
        try await Task.detached(priority: .utility) {
            try runV3Get(host: host, credentials: credentials, oids: oids, timeout: timeout)
        }.value
    }

    /// GETNEXT walk with USM, bounded exactly like the v2c one.
    static func walk(
        host: String, credentials: SNMPv3Credentials, root: String, maxRows: Int = 500,
        timeout: TimeInterval = 2
    ) async throws -> [(oid: String, value: SNMPValue)] {
        try await Task.detached(priority: .utility) {
            try runV3Walk(
                host: host, credentials: credentials, root: root, maxRows: maxRows,
                timeout: timeout)
        }.value
    }

    static func runV3Get(
        host: String, credentials: SNMPv3Credentials, oids: [String], timeout: TimeInterval
    ) throws -> [String: SNMPValue] {
        guard credentials.isValid else { throw ClientError.invalidCredentials }
        let (descriptor, destination) = try connection(host: host)
        defer { close(descriptor) }
        var session = try discover(descriptor: descriptor, destination: destination, timeout: timeout)
        let reply = try request(
            descriptor: descriptor, destination: destination, credentials: credentials,
            session: &session, pduTag: 0xA0, oids: oids, timeout: timeout)
        guard reply.tag == 0xA2 else { throw ClientError.malformedResponse }
        var values: [String: SNMPValue] = [:]
        for binding in reply.bindings { values[binding.oid] = binding.value }
        guard !values.isEmpty else { throw ClientError.malformedResponse }
        return values
    }

    static func runV3Walk(
        host: String, credentials: SNMPv3Credentials, root: String, maxRows: Int,
        timeout: TimeInterval
    ) throws -> [(oid: String, value: SNMPValue)] {
        guard credentials.isValid else { throw ClientError.invalidCredentials }
        let (descriptor, destination) = try connection(host: host)
        defer { close(descriptor) }
        var session = try discover(descriptor: descriptor, destination: destination, timeout: timeout)

        var rows: [(oid: String, value: SNMPValue)] = []
        var cursor = root
        while rows.count < max(1, maxRows) {
            let reply: (tag: UInt8, bindings: [(oid: String, value: SNMPValue)])
            do {
                reply = try request(
                    descriptor: descriptor, destination: destination, credentials: credentials,
                    session: &session, pduTag: 0xA1, oids: [cursor], timeout: timeout)
            } catch {
                if rows.isEmpty { throw error }
                break
            }
            guard let binding = reply.bindings.first else { break }
            if case .endOfMibView = binding.value { break }
            guard binding.oid.hasPrefix(root + "."), binding.oid != cursor else { break }
            rows.append(binding)
            cursor = binding.oid
        }
        return rows
    }

    /// RFC 3414 §4: an empty engine id with `reportable` set makes the agent
    /// answer with a Report that carries its engine id, boots and time.
    private static func discover(
        descriptor: Int32, destination: sockaddr_in, timeout: TimeInterval
    ) throws -> V3Session {
        let pdu = SNMPBER.pdu(
            tag: 0xA0, oids: [SNMPOID.systemName], requestID: Int.random(in: 1...Int(Int32.max)))
        let message = SNMPv3Message(
            messageID: Int.random(in: 1...Int(Int32.max)),
            scopedPDU: SNMPv3Message.scopedPDU(contextEngineID: [], pdu: pdu),
            securityLevel: .noAuthNoPriv)
        let reply = try exchange(
            descriptor: descriptor, destination: destination,
            request: message.berEncoded().bytes, timeout: timeout)
        guard let parsed = SNMPv3Message.parse(reply),
            !parsed.message.usm.engineID.isEmpty
        else { throw ClientError.malformedResponse }
        return V3Session(
            engineID: parsed.message.usm.engineID,
            engineBoots: parsed.message.usm.engineBoots,
            engineTime: parsed.message.usm.engineTime,
            discoveredAt: Date(), messageID: parsed.message.messageID, salt: 0)
    }

    /// Sends one signed (and, when the level asks for it, encrypted) request and
    /// returns its PDU tag and bindings. A `notInTimeWindow` Report is answered
    /// by rediscovering the engine once, which is what a reboot looks like.
    private static func request(
        descriptor: Int32, destination: sockaddr_in, credentials: SNMPv3Credentials,
        session: inout V3Session, pduTag: UInt8, oids: [String], timeout: TimeInterval
    ) throws -> (tag: UInt8, bindings: [(oid: String, value: SNMPValue)]) {
        for attempt in 0...1 {
            session.messageID &+= 1
            session.salt &+= 1
            let pdu = SNMPBER.pdu(
                tag: pduTag, oids: oids, requestID: Int.random(in: 1...Int(Int32.max)))
            let security = SNMPv3Security(
                credentials: credentials, engineID: session.engineID,
                engineBoots: session.engineBoots, engineTime: session.engineTime,
                engineDate: session.discoveredAt)
            let message = SNMPv3Message(
                messageID: session.messageID,
                scopedPDU: SNMPv3Message.scopedPDU(
                    contextEngineID: session.engineID, pdu: pdu),
                securityLevel: credentials.securityLevel, salt: session.salt)
            let reply = try exchange(
                descriptor: descriptor, destination: destination,
                request: security.encoded(message), timeout: timeout)
            guard let parsed = SNMPv3Message.parse(reply) else {
                throw ClientError.malformedResponse
            }
            // A report that fails the digest is how a wrong user or password
            // comes back: the agent cannot sign an answer for a key it does not
            // share.
            guard security.verifies(parsed, raw: reply) else {
                throw ClientError.invalidCredentials
            }
            guard let plaintext = security.plaintext(of: parsed),
                let scoped = SNMPv3Message.decodeScopedPDU(plaintext)
            else { throw ClientError.malformedResponse }
            let tag = scoped.pdu.first ?? 0
            let bindings = SNMPBER.pduBindings(scoped.pdu)
            guard tag == 0xA8 else { return (tag, bindings) }
            if bindings.contains(where: { $0.oid.hasPrefix("1.3.6.1.6.3.15.1.1.2.") }), attempt == 0 {
                session = try discover(
                    descriptor: descriptor, destination: destination, timeout: timeout)
                continue
            }
            throw reportError(bindings)
        }
        throw ClientError.invalidCredentials
    }

    /// Every usmStats report means the same thing to the user: the user name,
    /// the password or the security level is not what the switch expects.
    private static func reportError(_ bindings: [(oid: String, value: SNMPValue)]) -> ClientError {
        .invalidCredentials
    }

    private static func connection(host: String) throws -> (Int32, sockaddr_in) {
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let address = ipv4Address(for: trimmed) else {
            throw ClientError.invalidHost
        }
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { throw ClientError.invalidHost }
        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = UInt16(161).bigEndian
        destination.sin_addr = address
        return (descriptor, destination)
    }

    private static func connection(
        host: String, community: String
    ) throws -> (Int32, sockaddr_in) {
        let trimmedHost = host.trimmingCharacters(in: .whitespaces)
        guard !trimmedHost.isEmpty else { throw ClientError.invalidHost }
        guard !community.isEmpty else { throw ClientError.invalidCommunity }
        guard let address = ipv4Address(for: trimmedHost) else {
            throw ClientError.invalidHost
        }

        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { throw ClientError.invalidHost }

        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = UInt16(161).bigEndian
        destination.sin_addr = address
        return (descriptor, destination)
    }

    private static func exchange(
        descriptor: Int32, destination: sockaddr_in, request: [UInt8], timeout: TimeInterval
    ) throws -> [UInt8] {
        var destination = destination
        let sent = request.withUnsafeBytes { buffer in
            withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddr in
                    sendto(
                        descriptor, buffer.baseAddress, buffer.count, 0, sockaddr,
                        socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == request.count else { throw ClientError.timeout }

        var pollDescriptor = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        guard poll(&pollDescriptor, 1, Int32(timeout * 1000)) > 0 else {
            throw ClientError.timeout
        }
        var buffer = [UInt8](repeating: 0, count: 4096)
        let received = recv(descriptor, &buffer, buffer.count, 0)
        guard received > 0 else { throw ClientError.timeout }
        return Array(buffer.prefix(received))
    }

    private static func ipv4Address(for host: String) -> in_addr? {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_DGRAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0, let first = result else {
            return nil
        }
        defer { freeaddrinfo(first) }
        guard let address = first.pointee.ai_addr else { return nil }
        return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
    }
}
