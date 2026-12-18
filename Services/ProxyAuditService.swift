import Foundation
import SystemConfiguration

/// Reads the live system proxy dictionary and, when a PAC URL is configured,
/// fetches its text with a short timeout and a byte cap. It never evaluates the
/// PAC script and never changes any proxy setting.
enum ProxyAuditService {
    static let pacByteLimit = 262_144
    static let pacTimeout: TimeInterval = 5

    static func run() async -> ProxyAuditReport {
        let snapshot = read()
        var probe: ProxyPACProbeOutcome?
        if snapshot.settings.pacEnabled, let urlString = snapshot.settings.pacURL,
            let url = URL(string: urlString),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https"
        {
            probe = await fetchPAC(url)
        }
        return ProxyAuditAnalyzer.report(
            settings: snapshot.settings,
            scoped: snapshot.scoped,
            supplemental: snapshot.supplemental,
            servicesCount: snapshot.servicesCount,
            pacProbe: probe,
            at: Date())
    }

    private struct Snapshot {
        let settings: ProxySettings
        let scoped: [String: ProxySettings]
        let supplemental: [ProxySupplementalSettings]
        let servicesCount: Int
    }

    private static func read() -> Snapshot {
        guard let raw = SCDynamicStoreCopyProxies(nil) as? [String: Any] else {
            return Snapshot(settings: .empty, scoped: [:], supplemental: [], servicesCount: 0)
        }
        let settings = ProxySettingsParser.parse(raw)
        let scopedRaw = raw["Scoped"] as? [String: [String: Any]] ?? [:]
        let scoped = scopedRaw.mapValues { ProxySettingsParser.parse($0) }
        let supplementalRaw = raw["Supplemental"] as? [[String: Any]] ?? []
        let supplemental = supplementalRaw.map { item in
            ProxySupplementalSettings(
                domains: item["SupplementalMatchDomains"] as? [String] ?? [],
                settings: ProxySettingsParser.parse(item))
        }
        let servicesCount = (raw["Services"] as? [String: Any])?.count ?? 0
        return Snapshot(
            settings: settings, scoped: scoped, supplemental: supplemental,
            servicesCount: servicesCount)
    }

    private static func fetchPAC(_ url: URL) async -> ProxyPACProbeOutcome {
        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: pacTimeout)
        request.httpMethod = "GET"
        request.setValue("LanFi-ProxyAudit/1.0", forHTTPHeaderField: "User-Agent")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = pacTimeout
        configuration.timeoutIntervalForResource = 8
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                return ProxyPACProbeOutcome(
                    url: url.absoluteString, statusCode: nil, contentType: nil, byteCount: 0,
                    truncated: false, containsFindProxyForURL: nil,
                    error: String(localized: "the response was not HTTP"))
            }
            var data = Data()
            var truncated = false
            for try await byte in bytes {
                if data.count >= pacByteLimit {
                    truncated = true
                    bytes.task.cancel()
                    break
                }
                data.append(byte)
            }
            let text = String(decoding: data, as: UTF8.self)
            return ProxyPACProbeOutcome(
                url: url.absoluteString,
                statusCode: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"),
                byteCount: data.count,
                truncated: truncated,
                containsFindProxyForURL: http.statusCode == 200
                    ? text.contains("FindProxyForURL") : nil,
                error: nil)
        } catch {
            return ProxyPACProbeOutcome(
                url: url.absoluteString, statusCode: nil, contentType: nil, byteCount: nil,
                truncated: false, containsFindProxyForURL: nil, error: error.localizedDescription)
        }
    }
}
