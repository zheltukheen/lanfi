import Foundation
import LanFiCore

/// G35 — turns a profile into probe results. The service depends on the
/// protocol, so a test run never opens a socket or pings a gateway.
protocol ConnectivityCheckExecuting: Sendable {
    func execute(
        _ kind: ConnectivityCheckKind, profile: ConnectivityCheckProfile
    ) async -> ConnectivityCheckItem
}

struct SystemConnectivityCheckExecutor: ConnectivityCheckExecuting {
    var ping = PingService(probe: ICMPPingProbe())
    var routes = RouteTableReader()
    var probe = ConnectivityHTTPProbe()
    var dns = UDPDNSClient()

    func execute(
        _ kind: ConnectivityCheckKind, profile: ConnectivityCheckProfile
    ) async -> ConnectivityCheckItem {
        switch kind {
        case .gateway: return await gatewayCheck()
        case .dns: return await dnsCheck()
        case .http: return await httpCheck(profile)
        case .speed:
            return ConnectivityCheckItem(
                kind: .speed,
                outcome: .skipped,
                detail: String(localized: "Speed tests are not part of a scheduled run."),
                latencyMilliseconds: nil)
        }
    }

    private func gatewayCheck() async -> ConnectivityCheckItem {
        guard let gateway = (try? await routes.read())?.first(where: \.isDefault)?.gateway,
            !gateway.isEmpty
        else {
            return ConnectivityCheckItem(
                kind: .gateway, outcome: .failed,
                detail: String(localized: "No default gateway."), latencyMilliseconds: nil)
        }
        let statistics = await ping.run(host: gateway, count: 1, interval: 0, timeout: 1.5)
        guard let milliseconds = statistics.averageMilliseconds else {
            return ConnectivityCheckItem(
                kind: .gateway, outcome: .failed,
                detail: String(
                    format: String(localized: "%@ did not answer ICMP."), gateway),
                latencyMilliseconds: nil)
        }
        return ConnectivityCheckItem(
            kind: .gateway, outcome: .passed,
            detail: String(format: String(localized: "%@ · %@ ms"), gateway, "\(Int(milliseconds.rounded()))"),
            latencyMilliseconds: Int(milliseconds.rounded()))
    }

    private func dnsCheck() async -> ConnectivityCheckItem {
        let host = "captive.apple.com"
        do {
            let result = try await dns.lookup(
                host: host, type: .a, resolver: .system, timeout: 8)
            let values = result.records.map(\.value)
            guard !values.isEmpty else {
                return ConnectivityCheckItem(
                    kind: .dns, outcome: .failed,
                    detail: String(format: String(localized: "No A record for %@."), host),
                    latencyMilliseconds: nil)
            }
            return ConnectivityCheckItem(
                kind: .dns, outcome: .passed,
                detail: values.prefix(2).joined(separator: ", "), latencyMilliseconds: nil)
        } catch {
            return ConnectivityCheckItem(
                kind: .dns, outcome: .failed, detail: error.localizedDescription,
                latencyMilliseconds: nil)
        }
    }

    private func httpCheck(_ profile: ConnectivityCheckProfile) async -> ConnectivityCheckItem {
        guard let url = profile.httpURL else {
            return ConnectivityCheckItem(
                kind: .http, outcome: .failed,
                detail: String(localized: "The HTTP target is not a valid http(s) URL."),
                latencyMilliseconds: nil)
        }
        let outcome = await probe.probe(urlString: url.absoluteString)
        let verdict = ConnectivityProbeClassifier.classify(outcome)
        switch verdict {
        case .online:
            return ConnectivityCheckItem(
                kind: .http, outcome: .passed,
                detail: String(format: String(localized: "HTTP %lld"), outcome.statusCode ?? 0),
                latencyMilliseconds: outcome.latencyMilliseconds)
        case .captivePortal:
            return ConnectivityCheckItem(
                kind: .http, outcome: .failed,
                detail: String(localized: "A captive portal is intercepting the request."),
                latencyMilliseconds: outcome.latencyMilliseconds)
        case .offline, .unknown:
            return ConnectivityCheckItem(
                kind: .http, outcome: .failed,
                detail: String(localized: "The HTTP target did not answer."),
                latencyMilliseconds: outcome.latencyMilliseconds)
        }
    }
}

/// Pure assembly of one run, so ordering, skipped probes, the ICMP caveat and
/// the latency threshold are all testable without a network.
enum ConnectivityRunBuilder {
    static func items(
        profile: ConnectivityCheckProfile, results: [ConnectivityCheckItem]
    ) -> [ConnectivityCheckItem] {
        let byKind = Dictionary(results.map { ($0.kind, $0) }, uniquingKeysWith: { first, _ in first })
        var items = profile.normalizedChecks.map { kind in
            byKind[kind]
                ?? ConnectivityCheckItem(
                    kind: kind, outcome: .skipped,
                    detail: String(localized: "Not run."), latencyMilliseconds: nil)
        }
        // ICMP is blocked on many otherwise healthy networks. When the web
        // path passed, a silent gateway is "not measured", not "failed" —
        // the same rule the diagnostics use.
        if items.contains(where: { $0.kind == .http && $0.outcome == .passed }),
            let index = items.firstIndex(where: { $0.kind == .gateway && $0.outcome == .failed })
        {
            items[index].outcome = .skipped
            items[index].detail += " " + String(localized: "ICMP may be blocked; the HTTP check passed.")
        }
        return items
    }

    static func make(
        profile: ConnectivityCheckProfile, results: [ConnectivityCheckItem],
        startedAt: Date, finishedAt: Date
    ) -> ConnectivityCheckRun {
        var items = items(profile: profile, results: results)
        // Only a probe that actually ran can breach the threshold, and only a
        // run that is otherwise passing is turned into a failure by it.
        if !items.contains(where: { $0.outcome == .failed }),
            let limit = profile.maxLatencyMilliseconds,
            let slowest = items.filter({ $0.outcome == .passed }).compactMap(\.latencyMilliseconds)
                .max(),
            slowest > limit,
            let index = items.firstIndex(where: {
                $0.outcome == .passed && $0.latencyMilliseconds == slowest
            })
        {
            items[index].outcome = .failed
            items[index].detail +=
                " · "
                + String(
                    format: String(localized: "above the %lld ms threshold"), limit)
        }
        return ConnectivityCheckRun(
            profile: profile, items: items, startedAt: startedAt, finishedAt: finishedAt)
    }
}
