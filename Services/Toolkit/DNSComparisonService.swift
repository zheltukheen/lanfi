import Foundation
import LanFiCore

/// Queries the same name and type through UDP and DoH resolvers in parallel and
/// reports whether the answers agree. A resolver that times out is reported as
/// a failed row rather than quietly dropped, because "one server answered" is
/// the result that matters when port 53 is being intercepted.
enum SystemResolverProbeError: LocalizedError, Equatable {
    case unsupportedType
    case noAnswer
    case timedOut

    var errorDescription: String? {
        switch self {
        case .unsupportedType:
            return String(
                localized: "The system resolver path can only be checked for A and AAAA lookups.")
        case .noAnswer:
            return String(localized: "The macOS system resolver returned no address.")
        case .timedOut:
            return String(localized: "The macOS system resolver did not answer in time.")
        }
    }
}

/// The resolver path apps really use: `getaddrinfo`, which reads the macOS
/// resolver configuration, search domains and mDNSResponder cache.
protocol SystemResolverProbing: Sendable {
    func lookup(host: String, type: DNSRecordType, timeout: TimeInterval) async throws -> [String]
}

struct SystemResolverPath: SystemResolverProbing {
    func lookup(host: String, type: DNSRecordType, timeout: TimeInterval = 4) async throws -> [String] {
        let family: Int32
        switch type {
        case .a: family = AF_INET
        case .aaaa: family = AF_INET6
        default: throw SystemResolverProbeError.unsupportedType
        }
        return try await withThrowingTaskGroup(of: [String].self) { group in
            group.addTask { try await Self.resolve(host: host, family: family) }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(0, timeout) * 1_000_000_000))
                throw SystemResolverProbeError.timedOut
            }
            guard let first = try await group.next() else {
                throw SystemResolverProbeError.noAnswer
            }
            group.cancelAll()
            return first
        }
    }

    private static func resolve(host: String, family: Int32) async throws -> [String] {
        try await Task.detached(priority: .utility) {
            var hints = addrinfo()
            hints.ai_family = family
            hints.ai_socktype = SOCK_STREAM
            hints.ai_protocol = IPPROTO_TCP
            var result: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(host, "443", &hints, &result)
            defer { if let result { freeaddrinfo(result) } }
            guard status == 0, let first = result else {
                throw SystemResolverProbeError.noAnswer
            }
            var addresses: [String] = []
            var pointer: UnsafeMutablePointer<addrinfo>? = first
            while let current = pointer {
                if let address = current.pointee.ai_addr {
                    var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let length = socklen_t(address.pointee.sa_len)
                    if getnameinfo(
                        address, length, &buffer, socklen_t(buffer.count), nil, 0,
                        NI_NUMERICHOST) == 0
                    {
                        let value = String(cString: buffer)
                        if !addresses.contains(value) { addresses.append(value) }
                    }
                }
                pointer = current.pointee.ai_next
            }
            guard !addresses.isEmpty else { throw SystemResolverProbeError.noAnswer }
            return addresses
        }.value
    }
}

struct DNSComparisonService: Sendable {
    var udpClient: any DNSLookuping = UDPDNSClient()
    var dohClient: DoHDNSClient = DoHDNSClient()
    var dotClient: DoTDNSClient = DoTDNSClient()
    var doqClient: DoQDNSClient = DoQDNSClient()
    var systemResolver: any SystemResolverProbing = SystemResolverPath()

    func compare(
        host: String,
        type: DNSRecordType,
        udpResolvers: [DNSResolver] = DNSResolver.builtIn,
        dohResolvers: [DoHResolver] = DoHResolver.builtIn,
        dotResolvers: [DoTResolver] = DoTResolver.builtIn,
        doqResolvers: [DoQResolver] = DoQResolver.builtIn
    ) async -> DNSComparison {
        await withTaskGroup(of: DNSComparisonEntry.self) { group in
            if type == .a || type == .aaaa {
                group.addTask {
                    let started = Date()
                    do {
                        let addresses = try await systemResolver.lookup(
                            host: host, type: type, timeout: 4)
                        let records = addresses.map {
                            DNSRecord(name: host, type: type, ttl: 0, value: $0)
                        }
                        return DNSComparisonEntry(
                            id: "system:macos", name: String(localized: "macOS system resolver"),
                            transport: .system, records: records,
                            milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: nil)
                    } catch {
                        return DNSComparisonEntry(
                            id: "system:macos", name: String(localized: "macOS system resolver"),
                            transport: .system, records: [],
                            milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: error.localizedDescription)
                    }
                }
            }
            for resolver in udpResolvers {
                group.addTask {
                    let started = Date()
                    do {
                        let result = try await udpClient.lookup(
                            host: host, type: type, resolver: resolver, timeout: 4)
                        return DNSComparisonEntry(
                            id: "udp:\(resolver.id)", name: resolver.name, transport: .udp,
                            records: result.records, milliseconds: result.milliseconds,
                            failure: nil)
                    } catch {
                        return DNSComparisonEntry(
                            id: "udp:\(resolver.id)", name: resolver.name, transport: .udp,
                            records: [], milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: error.localizedDescription)
                    }
                }
            }
            for resolver in dohResolvers {
                group.addTask {
                    let started = Date()
                    do {
                        let result = try await dohClient.lookup(
                            host: host, type: type, resolver: resolver, timeout: 6)
                        return DNSComparisonEntry(
                            id: "doh:\(resolver.id)", name: resolver.name, transport: .doh,
                            records: result.records, milliseconds: result.milliseconds,
                            failure: nil)
                    } catch {
                        return DNSComparisonEntry(
                            id: "doh:\(resolver.id)", name: resolver.name, transport: .doh,
                            records: [], milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: error.localizedDescription)
                    }
                }
            }
            for resolver in dotResolvers {
                group.addTask {
                    let started = Date()
                    do {
                        let result = try await dotClient.lookup(
                            host: host, type: type, resolver: resolver, timeout: 6)
                        return DNSComparisonEntry(
                            id: "dot:\(resolver.id)", name: resolver.name, transport: .dot,
                            records: result.records, milliseconds: result.milliseconds,
                            failure: nil)
                    } catch {
                        return DNSComparisonEntry(
                            id: "dot:\(resolver.id)", name: resolver.name, transport: .dot,
                            records: [], milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: error.localizedDescription)
                    }
                }
            }
            for resolver in doqResolvers {
                group.addTask {
                    let started = Date()
                    do {
                        let result = try await doqClient.lookup(
                            host: host, type: type, resolver: resolver, timeout: 6)
                        return DNSComparisonEntry(
                            id: "doq:\(resolver.id)", name: resolver.name, transport: .doq,
                            records: result.records, milliseconds: result.milliseconds,
                            failure: nil)
                    } catch {
                        return DNSComparisonEntry(
                            id: "doq:\(resolver.id)", name: resolver.name, transport: .doq,
                            records: [], milliseconds: Int(Date().timeIntervalSince(started) * 1000),
                            failure: error.localizedDescription)
                    }
                }
            }
            var entries: [DNSComparisonEntry] = []
            for await entry in group {
                entries.append(entry)
            }
            entries.sort { lhs, rhs in
                if lhs.transport != rhs.transport { return lhs.transport.rank < rhs.transport.rank }
                return lhs.name < rhs.name
            }
            return DNSComparison(host: host, type: type, entries: entries)
        }
    }
}
