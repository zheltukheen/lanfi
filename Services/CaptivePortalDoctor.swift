import Foundation
import SystemConfiguration

/// One plain HTTP request that follows redirects and records every hop, so the
/// sign-in page URL can be shown even when the page itself is slow to load.
protocol CaptivePortalProbing: Sendable {
    func probe(url: URL) async -> CaptivePortalProbeOutcome
}

/// The live probe. It sends one GET to the Apple captive-portal endpoint with
/// an ephemeral session: no cookies, no cache and no shared credentials.
final class SystemCaptivePortalProbe: CaptivePortalProbing, @unchecked Sendable {
    func probe(url: URL) async -> CaptivePortalProbeOutcome {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.httpShouldHandleCookies = false

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        let collector = CaptivePortalRedirectCollector()
        let session = URLSession(
            configuration: configuration, delegate: collector, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let started = Date()
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
            return CaptivePortalProbeOutcome(
                statusCode: http?.statusCode,
                finalURL: http?.url?.absoluteString ?? response.url?.absoluteString,
                bodyPrefix: String(decoding: data.prefix(65_536), as: UTF8.self),
                redirects: collector.snapshot(),
                milliseconds: milliseconds,
                didFail: false
            )
        } catch {
            let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
            return CaptivePortalProbeOutcome(
                statusCode: nil,
                finalURL: nil,
                bodyPrefix: "",
                redirects: collector.snapshot(),
                milliseconds: milliseconds,
                didFail: true
            )
        }
    }
}

private final class CaptivePortalRedirectCollector: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var hops: [CaptivePortalHop] = []

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let url = response.url?.absoluteString ?? task.originalRequest?.url?.absoluteString ?? ""
        lock.lock()
        hops.append(CaptivePortalHop(url: url, statusCode: response.statusCode))
        lock.unlock()
        completionHandler(request)
    }

    func snapshot() -> [CaptivePortalHop] {
        lock.lock()
        defer { lock.unlock() }
        return hops
    }
}

/// Reads the system HTTP, HTTPS and SOCKS proxy settings. Nothing is changed.
enum SystemProxyReader {
    static func current() -> CaptivePortalProxy {
        guard let raw = SCDynamicStoreCopyProxies(nil) as? [String: Any] else { return .none }

        func endpoint(_ enable: String, _ host: String, _ port: String) -> String? {
            let enabled = (raw[enable] as? Int) == 1 || (raw[enable] as? Bool) == true
            guard enabled, let value = raw[host] as? String, !value.isEmpty else { return nil }
            let number = raw[port] as? Int ?? 0
            return number > 0 ? "\(value):\(number)" : value
        }

        return CaptivePortalProxy(
            http: endpoint(
                kSCPropNetProxiesHTTPEnable as String, kSCPropNetProxiesHTTPProxy as String,
                kSCPropNetProxiesHTTPPort as String),
            https: endpoint(
                kSCPropNetProxiesHTTPSEnable as String, kSCPropNetProxiesHTTPSProxy as String,
                kSCPropNetProxiesHTTPSPort as String),
            socks: endpoint(
                kSCPropNetProxiesSOCKSEnable as String, kSCPropNetProxiesSOCKSProxy as String,
                kSCPropNetProxiesSOCKSPort as String)
        )
    }
}

/// Runs the live portal probe and hands the result to the pure analyzer.
struct CaptivePortalDoctor: Sendable {
    var prober: any CaptivePortalProbing = SystemCaptivePortalProbe()
    var proxyProvider: @Sendable () -> CaptivePortalProxy = { SystemProxyReader.current() }

    func diagnose(dnsServers: [String] = []) async -> CaptivePortalDiagnosis {
        let url = URL(string: CaptivePortalAnalyzer.probeURL)!
        let outcome = await prober.probe(url: url)
        return CaptivePortalAnalyzer.analyze(
            probe: outcome, proxy: proxyProvider(), dnsServers: dnsServers)
    }
}
