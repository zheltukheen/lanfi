import Foundation

/// One response in the redirect chain that leads to a sign-in page.
struct CaptivePortalHop: Equatable, Sendable {
    let url: String
    let statusCode: Int
}

/// The system proxy settings that can stop a portal page from loading.
struct CaptivePortalProxy: Equatable, Sendable {
    let http: String?
    let https: String?
    let socks: String?

    static let none = CaptivePortalProxy(http: nil, https: nil, socks: nil)

    var isConfigured: Bool { http != nil || https != nil || socks != nil }

    /// All configured proxies in one short line, e.g. `web:8080 · secure:8443`.
    var summary: String {
        var parts: [String] = []
        if let http { parts.append("HTTP \(http)") }
        if let https { parts.append("HTTPS \(https)") }
        if let socks { parts.append("SOCKS \(socks)") }
        return parts.joined(separator: " · ")
    }
}

/// One plain-language line about the sign-in page or what blocks it.
struct CaptivePortalFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case portal
        case privatePage
        case publicPage
        case proxy
        case securePage
        case signInForm
        case noDNS
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

enum CaptivePortalOutcome: Equatable, Sendable {
    case portal
    case notCaptive
    case unreachable
}

/// What the portal probe found. `portalURL` is kept as the URL string the user
/// can open; a title is only shown when the page actually contains one.
struct CaptivePortalDiagnosis: Equatable, Sendable {
    let outcome: CaptivePortalOutcome
    let summary: String
    let portalURL: String?
    let portalHost: String?
    let pageTitle: String?
    let hops: [CaptivePortalHop]
    let findings: [CaptivePortalFinding]
    let milliseconds: Int?

    var canOpenPortal: Bool {
        guard let portalURL, let url = URL(string: portalURL) else { return false }
        return url.scheme == "http" || url.scheme == "https"
    }

    /// Plain text for the Copy button and for pasting into a ticket.
    var exportText: String {
        var lines = ["LanFi captive portal check", "", summary]
        if let pageTitle { lines.append("Page title: \(pageTitle)") }
        if let portalURL { lines.append("Sign-in page: \(portalURL)") }
        if !hops.isEmpty {
            lines.append("")
            lines.append("Redirect chain:")
            for hop in hops {
                lines.append("  \(hop.statusCode) \(hop.url)")
            }
        }
        if !findings.isEmpty {
            lines.append("")
            for finding in findings {
                lines.append("· \(finding.text)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

/// The raw answer from one probe of the Apple captive-portal endpoint.
struct CaptivePortalProbeOutcome: Equatable, Sendable {
    let statusCode: Int?
    let finalURL: String?
    let bodyPrefix: String
    /// Responses that redirected the request, in order.
    let redirects: [CaptivePortalHop]
    let milliseconds: Int?
    let didFail: Bool
}

/// Turns one probe of `captive.apple.com` into a verdict, the sign-in page URL
/// and the blockers that can be named from the local system state.
///
/// The analysis is pure. It never claims a proxy or DNS filter caused a fault;
/// it says what was seen and what to try next.
enum CaptivePortalAnalyzer {
    static let probeURL = "http://captive.apple.com/hotspot-detect.html"
    static let probeHost = "captive.apple.com"
    static let successMarker = "Success"

    static func analyze(
        probe: CaptivePortalProbeOutcome,
        proxy: CaptivePortalProxy = .none,
        dnsServers: [String] = []
    ) -> CaptivePortalDiagnosis {
        guard !probe.didFail, let status = probe.statusCode, status > 0 else {
            return CaptivePortalDiagnosis(
                outcome: .unreachable,
                summary: String(
                    localized:
                        "captive.apple.com did not answer. The internet may be offline, so no portal can be checked."
                ),
                portalURL: nil,
                portalHost: nil,
                pageTitle: nil,
                hops: [],
                findings: [],
                milliseconds: probe.milliseconds
            )
        }

        let finalURL = probe.finalURL
        let finalHost = finalURL.flatMap { URL(string: $0)?.host?.lowercased() }
        let body = probe.bodyPrefix
        let looksLikePage =
            body.localizedCaseInsensitiveContains("<html")
            || body.localizedCaseInsensitiveContains("<form")
            || body.localizedCaseInsensitiveContains("password")
        let isPortal =
            (300..<400).contains(status)
            || (finalHost != nil && finalHost != probeHost)
            || (status == 200 && !body.contains(successMarker) && looksLikePage)

        var hops = probe.redirects
        if let finalURL, !finalURL.isEmpty, hops.last?.url != finalURL {
            hops.append(CaptivePortalHop(url: finalURL, statusCode: status))
        }

        if !isPortal {
            if status == 200, body.contains(successMarker) {
                return CaptivePortalDiagnosis(
                    outcome: .notCaptive,
                    summary: String(
                        localized:
                            "captive.apple.com returned its Success marker, so no portal is intercepting traffic."
                    ),
                    portalURL: nil,
                    portalHost: nil,
                    pageTitle: nil,
                    hops: hops,
                    findings: [],
                    milliseconds: probe.milliseconds
                )
            }
            return CaptivePortalDiagnosis(
                outcome: .unreachable,
                summary: String(
                    format: String(
                        localized:
                            "The check endpoint answered HTTP %lld without its Success marker. No sign-in page was found."
                    ), status),
                portalURL: nil,
                portalHost: nil,
                pageTitle: nil,
                hops: hops,
                findings: [],
                milliseconds: probe.milliseconds
            )
        }

        let portalURL = finalURL ?? hops.last?.url
        let portalHost = finalHost ?? portalURL.flatMap { URL(string: $0)?.host?.lowercased() }
        let title = pageTitle(in: body)
        var findings: [CaptivePortalFinding] = []

        if let portalHost {
            if isLocalHost(portalHost) {
                findings.append(
                    CaptivePortalFinding(
                        kind: .privatePage,
                        text: String(
                            format: String(
                                localized:
                                    "The sign-in page is at %@, a private or local address. That is usually the router or the access point itself."
                            ), portalHost)))
            } else {
                findings.append(
                    CaptivePortalFinding(
                        kind: .publicPage,
                        text: String(
                            format: String(
                                localized:
                                    "The sign-in page is at %@, a public host. It must be reachable before you can sign in; a proxy or DNS filter can block it."
                            ), portalHost)))
            }
        }
        if let scheme = portalURL.flatMap({ URL(string: $0)?.scheme?.lowercased() }), scheme == "https" {
            findings.append(
                CaptivePortalFinding(
                    kind: .securePage,
                    text: String(
                        localized:
                            "The sign-in page uses HTTPS. Check that the page is served by this network before you enter a password."
                    )))
        }
        if proxy.isConfigured {
            findings.append(
                CaptivePortalFinding(
                    kind: .proxy,
                    text: String(
                        format: String(
                            localized:
                                "A system proxy is set (%@). A captive portal page may not load through a proxy; turn it off for this network and retry."
                        ), proxy.summary)))
        }
        if looksLikePage {
            findings.append(
                CaptivePortalFinding(
                    kind: .signInForm,
                    text: String(localized: "The page contains a sign-in form.")))
        }
        if dnsServers.isEmpty {
            findings.append(
                CaptivePortalFinding(
                    kind: .noDNS,
                    text: String(
                        localized:
                            "macOS reported no DNS server. The sign-in page name may not resolve until DNS is configured."
                    )))
        }

        let summary =
            portalURL.map {
                String(
                    format: String(localized: "A captive portal is intercepting traffic. Sign-in page: %@"), $0)
            }
            ?? String(localized: "A captive portal is intercepting traffic. Sign in to continue.")
        return CaptivePortalDiagnosis(
            outcome: .portal,
            summary: summary,
            portalURL: portalURL,
            portalHost: portalHost,
            pageTitle: title,
            hops: hops,
            findings: findings,
            milliseconds: probe.milliseconds
        )
    }

    /// Reads the page title without a HTML parser and collapses its whitespace.
    static func pageTitle(in html: String) -> String? {
        guard let open = html.range(of: "<title", options: .caseInsensitive),
            let openEnd = html.range(of: ">", range: open.upperBound..<html.endIndex),
            let close = html.range(
                of: "</title>", options: .caseInsensitive, range: openEnd.upperBound..<html.endIndex)
        else { return nil }
        let raw = html[openEnd.upperBound..<close.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let collapsed = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(120))
    }

    /// True for a literal private address or a local-only host name. A public
    /// name stays public: the scan cannot know what it resolves to here.
    static func isLocalHost(_ host: String) -> Bool {
        let host = host.lowercased()
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".lan")
            || host.hasSuffix(".home") || host.hasSuffix(".internal")
        {
            return true
        }
        if host.contains(":") {
            return host == "::1" || host.hasPrefix("fe80:") || host.hasPrefix("fc")
                || host.hasPrefix("fd")
        }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else {
            // A single-label name like "router" is resolved on the local network.
            return !host.contains(".")
        }
        if parts[0] == 10 || parts[0] == 127 { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        if parts[0] == 169 && parts[1] == 254 { return true }
        return false
    }
}
