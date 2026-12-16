import CoreWLAN
import Darwin
import Foundation
import SystemConfiguration
import LanFiCore

// MARK: - Snapshot

enum DiagnosticsSystem {
    static func snapshot() -> LinkSnapshot {
        let client = CWWiFiClient.shared()
        guard let interface = client.interface() else {
            return .empty
        }

        let ssid = interface.ssid()
        let bssid = interface.bssid()?.uppercased()
        let rssi = Int(interface.rssiValue())
        let noiseValue = Int(interface.noiseMeasurement())
        let noise = noiseValue == 0 ? nil : noiseValue
        let snr = noise.map { rssi - $0 }
        let channel = interface.wlanChannel()
        let addresses = addressSnapshots()
        let routes = systemRoutes()

        return LinkSnapshot(
            interfaceName: interface.interfaceName,
            ssid: ssid,
            bssid: bssid,
            powerOn: interface.powerOn(),
            serviceActive: interface.serviceActive(),
            rssi: rssi == 0 ? nil : rssi,
            noise: noise,
            snr: snr,
            transmitRateMbps: interface.transmitRate(),
            channel: channel?.channelNumber,
            band: bandLabel(channel?.channelBand),
            widthMHz: widthMHz(channel?.channelWidth),
            security: securityLabel(interface.security()),
            ipv4Addresses: addresses.ipv4,
            ipv6Addresses: addresses.ipv6,
            router: routes.router,
            dnsServers: routes.dns
        )
    }

    private static func bandLabel(_ band: CWChannelBand?) -> String? {
        switch band {
        case .band2GHz: return "2.4 GHz"
        case .band5GHz: return "5 GHz"
        case .band6GHz: return "6 GHz"
        default: return nil
        }
    }

    private static func securityLabel(_ security: CWSecurity) -> String {
        switch security {
        case .none: return "Open"
        case .WEP: return "WEP"
        case .dynamicWEP: return "Dynamic WEP"
        case .wpaPersonal: return "WPA Personal"
        case .wpaEnterprise: return "WPA Enterprise"
        case .wpa2Personal: return "WPA2 Personal"
        case .wpa2Enterprise: return "WPA2 Enterprise"
        case .wpa3Personal: return "WPA3 Personal"
        case .wpa3Enterprise: return "WPA3 Enterprise"
        case .wpa3Transition: return "WPA3 Transition"
        case .OWE: return "OWE"
        case .oweTransition: return "OWE Transition"
        default: return "Unknown"
        }
    }

    private static func widthMHz(_ width: CWChannelWidth?) -> Int? {
        switch width {
        case .width20MHz: return 20
        case .width40MHz: return 40
        case .width80MHz: return 80
        case .width160MHz: return 160
        default: return nil
        }
    }

    private static func addressSnapshots() -> (ipv4: [String], ipv6: [String]) {
        var ipv4: [String] = []
        var ipv6: [String] = []
        var addressPointer: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&addressPointer) == 0, let first = addressPointer else {
            return (ipv4, ipv6)
        }
        defer { freeifaddrs(first) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            guard let address = interface.ifa_addr else {
                pointer = interface.ifa_next
                continue
            }
            let family = address.pointee.sa_family
            guard family == UInt8(AF_INET) || family == UInt8(AF_INET6) else {
                pointer = interface.ifa_next
                continue
            }
            let name = String(cString: interface.ifa_name)
            if name == "lo0" || name.hasPrefix("utun") || name.hasPrefix("awdl") || name.hasPrefix("llw") {
                pointer = interface.ifa_next
                continue
            }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let length = socklen_t(address.pointee.sa_len)
            if getnameinfo(address, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let value = String(cString: host)
                if family == UInt8(AF_INET) {
                    if !ipv4.contains(value) { ipv4.append(value) }
                } else if !ipv6.contains(value) {
                    ipv6.append(value)
                }
            }
            pointer = interface.ifa_next
        }
        return (ipv4, ipv6)
    }

    private static func systemRoutes() -> (router: String?, dns: [String]) {
        guard let store = SCDynamicStoreCreate(nil, "LanFi.Diagnostics" as CFString, nil, nil) else {
            return (nil, [])
        }

        func value(_ key: String) -> [String: Any]? {
            guard let raw = SCDynamicStoreCopyValue(store, key as CFString) else { return nil }
            return raw as? [String: Any]
        }

        let dns = value("State:/Network/Global/DNS")
        // With a VPN the global route points at the tunnel endpoint. The
        // "Router" node and its ping should describe the LAN router the
        // Wi-Fi link actually talks to.
        return (
            DefaultGateway.resolve(),
            dns?["ServerAddresses"] as? [String] ?? []
        )
    }
}

// MARK: - Transport

protocol DiagnosticsTransport {
    func ping(host: String, count: Int) async -> PingResult?
    func resolve(host: String) async -> DNSResult?
    func httpCheck(url: URL) async -> HTTPResult?
}

struct SystemDiagnosticsTransport: DiagnosticsTransport {
    /// Native ICMP: no `/sbin/ping` child, so macOS cannot withdraw Local
    /// Network access from the probe. One second per packet, like `-W 1000`.
    func ping(host: String, count: Int) async -> PingResult? {
        await NativePing.ping(host: host, count: count, timeoutMilliseconds: 1000)
    }

    func resolve(host: String) async -> DNSResult? {
        await Task.detached(priority: .utility) {
            let start = Date()
            var hints = addrinfo()
            hints.ai_family = AF_UNSPEC
            hints.ai_socktype = SOCK_STREAM
            hints.ai_protocol = IPPROTO_TCP

            var result: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(host, "443", &hints, &result)
            defer { if let result { freeaddrinfo(result) } }
            guard status == 0, let first = result else { return nil }

            var addresses: [String] = []
            var pointer: UnsafeMutablePointer<addrinfo>? = first
            while let current = pointer {
                if let address = current.pointee.ai_addr {
                    var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let length = socklen_t(address.pointee.sa_len)
                    if getnameinfo(address, length, &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let value = String(cString: buffer)
                        if !addresses.contains(value) { addresses.append(value) }
                    }
                }
                pointer = current.pointee.ai_next
            }

            let milliseconds = Int(Date().timeIntervalSince(start) * 1000)
            guard !addresses.isEmpty else { return nil }
            return DNSResult(host: host, addresses: addresses, milliseconds: milliseconds)
        }.value
    }

    func httpCheck(url: URL) async -> HTTPResult? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let start = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            let milliseconds = Int(Date().timeIntervalSince(start) * 1000)
            return HTTPResult(
                statusCode: http?.statusCode ?? 0,
                finalURL: http?.url,
                bodyPrefix: String(decoding: data.prefix(256), as: UTF8.self),
                milliseconds: milliseconds
            )
        } catch {
            return nil
        }
    }
}

// MARK: - Engine

struct NetworkDiagnosticsEngine {
    let transport: DiagnosticsTransport
    let snapshotProvider: () -> LinkSnapshot
    let gatewayTimeoutMilliseconds: Int
    let publicHost: String
    /// Phase timings for the path verdict. Injected so a test never needs the
    /// network; returning nil simply leaves those layers unchecked.
    let timingProbe: (URL) async -> HTTPTimings?

    init(
        transport: DiagnosticsTransport = SystemDiagnosticsTransport(),
        snapshotProvider: @escaping () -> LinkSnapshot = DiagnosticsSystem.snapshot,
        gatewayTimeoutMilliseconds: Int = 3000,
        publicHost: String = "1.1.1.1",
        timingProbe: @escaping (URL) async -> HTTPTimings? = { url in
            try? await HTTPTimingProbe.measure(url)
        }
    ) {
        self.transport = transport
        self.snapshotProvider = snapshotProvider
        self.gatewayTimeoutMilliseconds = gatewayTimeoutMilliseconds
        self.publicHost = publicHost
        self.timingProbe = timingProbe
    }

    func run() async -> DiagnosticsReport {
        #if DEBUG
            if DemoData.isEnabled { return DemoData.diagnosticsReport() }
        #endif
        let startedAt = Date()
        let snapshot = snapshotProvider()
        let startedMilliseconds = Self.monotonicMilliseconds()

        let router = snapshot.router
        let gatewayTask = Task { () -> PingResult? in
            guard let router else { return nil }
            return await transport.ping(host: router, count: 3)
        }
        let dnsTask = Task { await transport.resolve(host: "captive.apple.com") }
        let httpTask = Task {
            await transport.httpCheck(url: URL(string: "https://captive.apple.com/hotspot-detect.html")!)
        }
        let latencyTask = Task { await transport.ping(host: publicHost, count: 4) }
        // The same page the HTTP check uses, timed per phase. A failure here
        // only removes evidence from the path verdict; it never fails the run.
        let probe = timingProbe
        let timingTask = Task {
            await probe(URL(string: "https://captive.apple.com/hotspot-detect.html")!)
        }

        let gateway = await gatewayTask.value
        let dns = await dnsTask.value
        let http = await httpTask.value
        let latency = await latencyTask.value
        let timings = await timingTask.value
        let elapsed = max(0, Self.monotonicMilliseconds() - startedMilliseconds)

        let checks = DiagnosticCheckBuilder.checks(
            snapshot: snapshot,
            gateway: gateway,
            dns: dns,
            http: http,
            latency: latency,
            elapsedMilliseconds: elapsed,
            publicHost: publicHost
        )

        // Every number is the measured one, or nil. A phase that did not run
        // leaves its layer unchecked instead of passing by default.
        let signals = PathSignals(
            rssi: snapshot.rssi,
            snr: snapshot.snr,
            gatewayMs: gateway?.averageMilliseconds,
            upstreamMs: latency?.averageMilliseconds,
            lossPercent: latency?.packetLossPercent,
            dnsMs: timings?.dns.map { $0 * 1000 },
            tlsMs: timings?.tlsHandshake.map { $0 * 1000 },
            firstByteMs: timings?.timeToFirstByte.map { $0 * 1000 }
        )

        var diagnosis = PathDiagnoser.diagnose(signals)
        diagnosis.signals = signals
        return DiagnosticsReport(
            id: UUID().uuidString,
            startedAt: startedAt,
            finishedAt: Date(),
            snapshot: snapshot,
            checks: checks,
            pathDiagnosis: diagnosis
        )
    }

    private static func monotonicMilliseconds() -> Int {
        Int(ProcessInfo.processInfo.systemUptime * 1000)
    }
}

enum DiagnosticScoring {
    static func signalStatus(rssi: Int) -> DiagnosticStatus {
        if rssi >= -60 { return .pass }
        if rssi >= -75 { return .warning }
        return .fail
    }

    static func securityStatus(_ security: String?) -> DiagnosticStatus {
        guard let security else { return .warning }
        let lower = security.lowercased()
        if lower.contains("open") || lower.contains("wep") { return .fail }
        if lower.contains("wpa ") || lower.contains("wpa2") { return .warning }
        return .pass
    }

    static func latencyStatus(_ ping: PingResult?) -> DiagnosticStatus {
        guard let ping else { return .fail }
        if ping.packetLossPercent > 10 { return .fail }
        guard let average = ping.averageMilliseconds else { return .fail }
        if average > 150 { return .fail }
        if average > 80 || (ping.standardDeviationMilliseconds ?? 0) > 30 { return .warning }
        return .pass
    }

    static func overall(_ checks: [DiagnosticCheck]) -> DiagnosticStatus {
        if checks.contains(where: { $0.status == .fail }) { return .fail }
        if checks.contains(where: { $0.status == .warning }) { return .warning }
        return .pass
    }
}
