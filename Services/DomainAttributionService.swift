import AppKit
import Darwin
import Foundation
import LanFiCore
import Network
import UniformTypeIdentifiers

/// P3.6 — attributes host names to the apps that contacted them.
///
/// Sources, in order: an IP → host index built from HAR archives the user
/// opened in LanFi (only `serverIPAddress` and `host`), then cached reverse DNS
/// of the remote endpoints in `lsof`. Payload, paths, query strings, cookies
/// and URLs are never read or stored. LanFi's own process is excluded.
@MainActor
final class DomainAttributionModel: ObservableObject {
    static let shared = DomainAttributionModel()
    static let sampleInterval: TimeInterval = 300

    @Published private(set) var attribution: AppDomainAttribution = .empty
    @Published private(set) var isSampling = false
    @Published private(set) var lastSampleAt: Date?
    @Published private(set) var unknownEndpoints = 0

    private let poller = RepeatingTimer()
    private var isSampleInFlight = false
    private var httpIndex: [String: String] = [:]
    private var reverseCache: [String: String?] = [:]
    private let file: LocalJSONFile<AppDomainAttribution>
    private let indexFile: LocalJSONFile<[String: String]>

    init(
        fileURL: URL = DomainAttributionModel.defaultFileURL,
        indexURL: URL = DomainAttributionModel.defaultIndexURL
    ) {
        file = LocalJSONFile(url: fileURL, dates: .iso8601, sortedKeys: true)
        indexFile = LocalJSONFile(url: indexURL, sortedKeys: true)
    }

    nonisolated static var defaultFileURL: URL {
        LanFiPaths.support().appendingPathComponent("app-domains.json")
    }

    nonisolated static var defaultIndexURL: URL {
        LanFiPaths.support().appendingPathComponent("http-domain-index.json")
    }

    private var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: AppSettingsKey.processTrafficEnabled.rawValue)
    }

    func start() {
        load()
        poller.start(interval: Self.sampleInterval, tolerance: 0.4, immediately: true) { [weak self] in
            await self?.sampleNow()
        }
    }

    func stop() {
        poller.stop()
    }

    /// Merges the IP → host hints from a user-opened HAR. Only host names are
    /// kept; the archive itself is never copied into Application Support.
    func recordHTTPCapture(_ traffic: HARTraffic) {
        let index = DomainAttributionRules.httpDomainIndex(from: traffic)
        guard !index.isEmpty else { return }
        for (ip, domain) in index {
            httpIndex[ip] = domain
        }
        saveIndex()
    }

    func sampleNow() async {
        guard isEnabled, !isSampleInFlight else { return }
        isSampleInFlight = true
        isSampling = true
        defer {
            isSampleInFlight = false
            isSampling = false
        }
        do {
            let connections = try await OpenConnectionsService.fetch(includeListeners: false)
            var addressesByApp: [String: Set<String>] = [:]
            for connection in connections {
                guard
                    !DomainAttributionRules.isOwnProcess(
                        connection.process, pid: connection.pid),
                    let address = DomainAttributionRules.remoteAddress(connection.remote)
                else { continue }
                addressesByApp[connection.process, default: []].insert(address)
            }
            var unknown = 0
            for (app, addresses) in addressesByApp {
                for address in addresses {
                    guard let resolved = await domainResult(for: address) else {
                        unknown += 1
                        continue
                    }
                    attribution.record(
                        app: app, domain: resolved.domain, source: resolved.source)
                }
            }
            unknownEndpoints = unknown
            if let cutoff = Calendar.current.date(
                byAdding: .day, value: -AppDomainAttribution.retentionDays, to: Date())
            {
                attribution.prune(before: cutoff)
            }
            lastSampleAt = Date()
            save()
        } catch {
            // lsof can be missing or restricted; the next tick retries and the
            // screen simply keeps the last attribution it had.
        }
    }

    func reset() {
        attribution = .empty
        save()
    }

    func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "LanFi-app-domains.csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? attribution.csv().write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - Resolution

    func domain(for address: String) async -> String? {
        await domainResult(for: address)?.domain
    }

    func domainResult(for address: String) async -> (domain: String, source: DomainAttributionSource)? {
        if let cached = reverseCache[address] {
            guard let cached else { return nil }
            let source: DomainAttributionSource =
                httpIndex[address].flatMap(DomainAttributionRules.normalize) == cached ? .harHint : .reverseDNS
            return (cached, source)
        }
        if let known = httpIndex[address], let domain = DomainAttributionRules.normalize(known) {
            reverseCache[address] = domain
            return (domain, .harHint)
        }
        let resolved = await Task.detached(priority: .utility) {
            Self.reverseDNS(address)
        }.value
        let domain = resolved.flatMap(DomainAttributionRules.normalize)
        reverseCache[address] = domain
        guard let domain else { return nil }
        return (domain, .reverseDNS)
    }

    nonisolated static func reverseDNS(_ address: String) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result: Int32
        if LanFiCore.IPv4Address(address) != nil {
            var socketAddress = sockaddr_in()
            socketAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            socketAddress.sin_family = sa_family_t(AF_INET)
            guard inet_pton(AF_INET, address, &socketAddress.sin_addr) == 1 else {
                return nil
            }
            result = withUnsafePointer(to: &socketAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    getnameinfo(
                        address, socklen_t(MemoryLayout<sockaddr_in>.size),
                        &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
                }
            }
        } else if IPv6Address(address) != nil {
            var socketAddress = sockaddr_in6()
            socketAddress.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            socketAddress.sin6_family = sa_family_t(AF_INET6)
            guard inet_pton(AF_INET6, address, &socketAddress.sin6_addr) == 1 else {
                return nil
            }
            result = withUnsafePointer(to: &socketAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    getnameinfo(
                        address, socklen_t(MemoryLayout<sockaddr_in6>.size),
                        &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
                }
            }
        } else {
            return nil
        }
        guard result == 0 else { return nil }
        return String(cString: host)
    }

    // MARK: - Persistence

    func load() {
        if let stored = file.load() { attribution = stored }
        if let index = indexFile.load() { httpIndex = index }
    }

    private func save() {
        file.save(attribution)
    }

    private func saveIndex() {
        indexFile.save(httpIndex)
    }
}
