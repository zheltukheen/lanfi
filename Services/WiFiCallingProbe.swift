import Foundation
import LanFiCore

/// The DNS half of a Wi-Fi Calling check: can this network resolve the
/// carrier's ePDG? A resolved name is a prerequisite, not proof that IKEv2 on
/// UDP 500/4500 gets through, so the view words it that way.
/// The four resolver outcomes. Stored as a status so the label is rebuilt in
/// the current language at display time instead of keeping an old translation.
enum WiFiCallingDNSStatus: String, Equatable, Sendable {
    case resolved
    case empty
    case timedOut
    case failed
}

struct WiFiCallingDNSResult: Identifiable, Equatable, Sendable {
    var id: String { host }
    let host: String
    let addresses: [String]
    let elapsedMilliseconds: Int
    let error: String?
    let status: WiFiCallingDNSStatus

    init(
        host: String, addresses: [String], elapsedMilliseconds: Int, error: String?,
        status: WiFiCallingDNSStatus? = nil
    ) {
        self.host = host
        self.addresses = addresses
        self.elapsedMilliseconds = elapsedMilliseconds
        self.error = error
        if let status {
            self.status = status
        } else if !addresses.isEmpty {
            self.status = .resolved
        } else if error != nil {
            self.status = .failed
        } else {
            self.status = .empty
        }
    }

    var resolved: Bool { !addresses.isEmpty }
}

enum WiFiCallingProbe {
    /// Resolves each candidate host in order. Failures are reported per host
    /// instead of aborting, because the padded and unpadded names differ.
    static func resolve(hosts: [String], timeoutSeconds: TimeInterval = 5) async -> [WiFiCallingDNSResult] {
        var results: [WiFiCallingDNSResult] = []
        for host in hosts {
            results.append(await resolve(host: host, timeoutSeconds: timeoutSeconds))
        }
        return results
    }

    static func resolve(host: String, timeoutSeconds: TimeInterval = 5) async -> WiFiCallingDNSResult {
        await withTaskGroup(of: WiFiCallingDNSResult.self) { group in
            group.addTask { lookup(host: host) }
            group.addTask {
                try? await Task.sleep(
                    nanoseconds: UInt64(max(0.1, timeoutSeconds) * 1_000_000_000))
                return WiFiCallingDNSResult(
                    host: host, addresses: [], elapsedMilliseconds: Int(timeoutSeconds * 1000),
                    error: String(localized: "The lookup timed out."), status: .timedOut)
            }
            let first =
                await group.next()
                ?? WiFiCallingDNSResult(
                    host: host, addresses: [], elapsedMilliseconds: 0,
                    error: String(localized: "The lookup did not run."), status: .failed)
            group.cancelAll()
            return first
        }
    }

    private static func lookup(host: String) -> WiFiCallingDNSResult {
        let started = Date()
        var hints = addrinfo()
        hints.ai_socktype = SOCK_DGRAM
        hints.ai_family = AF_UNSPEC
        var pointer: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, nil, &hints, &pointer)
        defer { if pointer != nil { freeaddrinfo(pointer) } }
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        guard status == 0, let first = pointer else {
            return WiFiCallingDNSResult(
                host: host, addresses: [], elapsedMilliseconds: elapsed,
                error: gai_strerror(status).map { String(cString: $0) }
                    ?? String(localized: "The lookup failed."),
                status: .failed)
        }
        var addresses: [String] = []
        var current: UnsafeMutablePointer<addrinfo>? = first
        while let entry = current {
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let length = socklen_t(entry.pointee.ai_addrlen)
            if getnameinfo(
                entry.pointee.ai_addr, length, &buffer, socklen_t(buffer.count),
                nil, 0, NI_NUMERICHOST) == 0
            {
                let text = String(cString: buffer)
                if !text.isEmpty, !addresses.contains(text) { addresses.append(text) }
            }
            current = entry.pointee.ai_next
        }
        return WiFiCallingDNSResult(
            host: host, addresses: addresses, elapsedMilliseconds: elapsed, error: nil,
            status: addresses.isEmpty ? .empty : .resolved)
    }
}
