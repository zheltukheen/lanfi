import Foundation

/// One HTTPS handshake from LanFi to a probe host, judged twice: with the
/// system trust settings and with the system roots alone.
struct TLSInterceptionProbe: Identifiable, Equatable, Sendable {
    let host: String
    let rootSubject: String?
    let trustedBySystem: Bool
    let validWithSystemRootsOnly: Bool
    let error: String?

    var id: String { host }

    var wasIntercepted: Bool { error == nil && trustedBySystem && !validWithSystemRootsOnly }
    var isPublicTrust: Bool { error == nil && validWithSystemRootsOnly }
    var isUntrusted: Bool { error == nil && !trustedBySystem }

    var statusText: String {
        if let error { return error }
        if wasIntercepted { return String(localized: "Locally trusted CA") }
        if isPublicTrust { return String(localized: "System roots only") }
        return String(localized: "Not trusted")
    }
}

/// The result of the interception check. It describes only the handshakes
/// LanFi made itself: an app without a network extension cannot see the traffic
/// of other apps, and a locally trusted CA can belong to a company, a debugging
/// proxy or an attacker alike.
struct TLSInterceptionReport: Equatable, Sendable {
    enum Verdict: Equatable, Sendable {
        case intercepted
        case notDetected
        case unknown

        var title: String {
            switch self {
            case .intercepted: return String(localized: "Locally trusted CA in path")
            case .notDetected: return String(localized: "No local CA seen")
            case .unknown: return String(localized: "Not measured")
            }
        }
    }

    let verdict: Verdict
    let summary: String
    let probes: [TLSInterceptionProbe]
    let proxy: CaptivePortalProxy
    let checkedAt: Date

    var interceptedCount: Int { probes.filter(\.wasIntercepted).count }
    var checkedCount: Int { probes.filter { $0.error == nil }.count }

    var proxyNote: String? {
        guard proxy.isConfigured else { return nil }
        return String(
            format: String(
                localized:
                    "A system proxy is set (%@). These probes followed the system network settings."),
            proxy.summary)
    }

    var exportText: String {
        var lines = ["LanFi TLS interception check", "", summary, ""]
        for probe in probes {
            let root = probe.rootSubject ?? "—"
            lines.append("\(probe.host)\t\(probe.statusText)\t\(root)")
        }
        if let proxyNote {
            lines.append("")
            lines.append(proxyNote)
        }
        return lines.joined(separator: "\n")
    }
}

/// Pure verdict over the probe results, so the wording and the trust rule can
/// be tested without a network or a keychain.
enum TLSInterceptionAnalyzer {
    static let defaultHosts = ["www.apple.com", "www.cloudflare.com", "www.google.com"]
    static let defaultPort: UInt16 = 443

    static func analyze(
        probes: [TLSInterceptionProbe],
        proxy: CaptivePortalProxy = .none,
        checkedAt: Date = Date()
    ) -> TLSInterceptionReport {
        let checked = probes.filter { $0.error == nil }
        let intercepted = checked.filter(\.wasIntercepted)

        let verdict: TLSInterceptionReport.Verdict
        let summary: String
        if !intercepted.isEmpty {
            verdict = .intercepted
            summary = String(
                format: String(
                    localized:
                        "HTTPS from LanFi to %lld of %lld probe hosts was re-signed by a CA that is trusted only through local settings. This describes this app's path, not proof that other apps are inspected."
                ), intercepted.count, checked.count)
        } else if checked.isEmpty {
            verdict = .unknown
            summary = String(
                localized:
                    "No probe host completed a TLS handshake, so interception cannot be judged.")
        } else {
            verdict = .notDetected
            summary = String(
                format: String(
                    localized:
                        "All %lld probe hosts validated with the system roots alone. Interception on other hosts or in other apps is not ruled out."
                ), checked.count)
        }

        return TLSInterceptionReport(
            verdict: verdict,
            summary: summary,
            probes: probes,
            proxy: proxy,
            checkedAt: checkedAt
        )
    }
}
