import Foundation

struct ProxyEndpoint: Equatable, Sendable {
    let host: String
    let port: Int?

    var text: String {
        guard let port else { return host }
        return "\(host):\(port)"
    }
}

/// The system proxy keys macOS uses. A missing enable key means off; an enable
/// key with a nonzero value means on. The PAC script itself is never executed.
struct ProxySettings: Equatable, Sendable {
    var http: ProxyEndpoint?
    var https: ProxyEndpoint?
    var socks: ProxyEndpoint?
    var pacEnabled: Bool
    var pacURL: String?
    var pacInline: Bool
    var autoDiscovery: Bool
    var exceptions: [String]
    var excludeSimpleHostnames: Bool
    var fallbackAllowed: Bool

    static let empty = ProxySettings(
        http: nil, https: nil, socks: nil, pacEnabled: false, pacURL: nil, pacInline: false,
        autoDiscovery: false, exceptions: [], excludeSimpleHostnames: false, fallbackAllowed: true)

    var hasAnyProxy: Bool {
        http != nil || https != nil || socks != nil || pacEnabled || autoDiscovery
    }

    var enabledCount: Int {
        [http != nil, https != nil, socks != nil, pacEnabled, autoDiscovery].filter { $0 }.count
    }

    var summary: String {
        var parts: [String] = []
        if let http { parts.append("HTTP \(http.text)") }
        if let https { parts.append("HTTPS \(https.text)") }
        if let socks { parts.append("SOCKS \(socks.text)") }
        if pacEnabled {
            parts.append(
                pacURL.map { "PAC \($0)" }
                    ?? (pacInline
                        ? String(localized: "PAC inline script")
                        : String(localized: "PAC enabled"))
            )
        }
        if autoDiscovery { parts.append("WPAD") }
        return parts.isEmpty ? String(localized: "no proxy enabled") : parts.joined(separator: " · ")
    }
}

enum ProxySettingsParser {
    static func parse(_ raw: [String: Any]) -> ProxySettings {
        func enabled(_ key: String) -> Bool {
            if let number = raw[key] as? NSNumber { return number.intValue != 0 }
            if let flag = raw[key] as? Bool { return flag }
            return false
        }
        func endpoint(_ enableKey: String, _ hostKey: String, _ portKey: String) -> ProxyEndpoint? {
            guard enabled(enableKey), let host = raw[hostKey] as? String, !host.isEmpty else {
                return nil
            }
            let port = (raw[portKey] as? NSNumber)?.intValue
            return ProxyEndpoint(host: host, port: port)
        }
        let url = (raw["ProxyAutoConfigURLString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let inline = (raw["ProxyAutoConfigJavaScript"] as? String) ?? ""

        return ProxySettings(
            http: endpoint("HTTPEnable", "HTTPProxy", "HTTPPort"),
            https: endpoint("HTTPSEnable", "HTTPSProxy", "HTTPSPort"),
            socks: endpoint("SOCKSEnable", "SOCKSProxy", "SOCKSPort"),
            pacEnabled: enabled("ProxyAutoConfigEnable"),
            pacURL: (url?.isEmpty ?? true) ? nil : url,
            pacInline: !inline.isEmpty,
            autoDiscovery: enabled("ProxyAutoDiscoveryEnable"),
            exceptions: raw["ExceptionsList"] as? [String] ?? [],
            excludeSimpleHostnames: enabled("ExcludeSimpleHostnames"),
            fallbackAllowed: raw["FallBackAllowed"] == nil ? true : enabled("FallBackAllowed")
        )
    }
}

struct ProxySupplementalSettings: Identifiable, Equatable, Sendable {
    let domains: [String]
    let settings: ProxySettings

    var id: String { domains.joined(separator: ",") + "|" + settings.summary }
}

struct ProxyPACProbeOutcome: Equatable, Sendable {
    let url: String
    let statusCode: Int?
    let contentType: String?
    let byteCount: Int?
    let truncated: Bool
    let containsFindProxyForURL: Bool?
    let error: String?
}

struct ProxyAuditFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case noProxy
        case proxy
        case pac
        case pacProbe
        case wpad
        case noFallback
        case scoped
        case supplemental
        case perApp
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct ProxyAuditReport: Equatable, Sendable {
    let generatedAt: Date
    let settings: ProxySettings
    let scoped: [String: ProxySettings]
    let supplemental: [ProxySupplementalSettings]
    let servicesCount: Int
    let pacProbe: ProxyPACProbeOutcome?
    let findings: [ProxyAuditFinding]

    var caveat: String {
        String(
            localized:
                "This describes the system proxy configuration, not what each app uses. The PAC script was not executed; an app can override proxies in its own settings."
        )
    }
}

/// Turns the stored proxy dictionary and an optional PAC fetch into plain
/// findings. A missing PAC token is not proof the PAC is invalid, and a
/// configured proxy is not proof that any app sends traffic through it.
enum ProxyAuditAnalyzer {
    static func report(
        settings: ProxySettings,
        scoped: [String: ProxySettings] = [:],
        supplemental: [ProxySupplementalSettings] = [],
        servicesCount: Int = 0,
        pacProbe: ProxyPACProbeOutcome? = nil,
        at now: Date = Date()
    ) -> ProxyAuditReport {
        var findings: [ProxyAuditFinding] = []

        if !settings.hasAnyProxy, scoped.isEmpty, supplemental.isEmpty, servicesCount == 0 {
            findings.append(
                ProxyAuditFinding(
                    kind: .noProxy,
                    text: String(
                        localized:
                            "The global system proxy dictionary has no HTTP, HTTPS, SOCKS, PAC or auto-discovery proxy enabled. Apps can still use their own proxy settings."
                    )))
        }

        if let http = settings.http {
            findings.append(
                ProxyAuditFinding(
                    kind: .proxy,
                    text: String(
                        format: String(localized: "The system proxy dictionary enables HTTP proxy %@."),
                        http.text)))
        }
        if let https = settings.https {
            findings.append(
                ProxyAuditFinding(
                    kind: .proxy,
                    text: String(
                        format: String(localized: "The system proxy dictionary enables HTTPS proxy %@."),
                        https.text)))
        }
        if let socks = settings.socks {
            findings.append(
                ProxyAuditFinding(
                    kind: .proxy,
                    text: String(
                        format: String(localized: "The system proxy dictionary enables SOCKS proxy %@."),
                        socks.text)))
        }

        if settings.pacEnabled {
            if let url = settings.pacURL {
                findings.append(
                    ProxyAuditFinding(
                        kind: .pac, text: String(format: String(localized: "PAC is enabled and points at %@."), url)))
                if let pacProbe {
                    findings.append(ProxyAuditFinding(kind: .pacProbe, text: pacProbeText(pacProbe)))
                } else {
                    findings.append(
                        ProxyAuditFinding(
                            kind: .pacProbe,
                            text: String(
                                localized:
                                    "The PAC URL was not fetched, so its content is unknown.")))
                }
            } else if settings.pacInline {
                findings.append(
                    ProxyAuditFinding(
                        kind: .pac,
                        text: String(
                            localized:
                                "PAC is enabled with inline JavaScript and no URL. The inline script was not executed; this audit cannot tell which proxy it selects."
                        )))
            } else {
                findings.append(
                    ProxyAuditFinding(
                        kind: .pac,
                        text: String(
                            localized:
                                "PAC is enabled but no PAC URL or inline script is present.")))
            }
        }

        if settings.autoDiscovery {
            findings.append(
                ProxyAuditFinding(
                    kind: .wpad,
                    text: String(
                        localized:
                            "Automatic proxy discovery (WPAD) is enabled. macOS does not expose the discovered script in the system proxy dictionary, so this audit cannot check it."
                    )))
        }

        if !settings.fallbackAllowed {
            findings.append(
                ProxyAuditFinding(
                    kind: .noFallback,
                    text: String(
                        localized:
                            "Fallback is disabled (FallbackAllowed = 0): a proxy failure leaves no direct path for apps that honour this setting."
                    )))
        }

        if !scoped.isEmpty {
            findings.append(
                ProxyAuditFinding(
                    kind: .scoped,
                    text: String(
                        format: String(
                            localized:
                                "Interface-scoped proxy entries exist for %@; the global dictionary alone does not describe them."
                        ), scoped.keys.sorted().joined(separator: ", "))))
        }

        if !supplemental.isEmpty {
            let domains = supplemental.flatMap(\.domains)
            let label =
                domains.isEmpty
                ? String(localized: "listed domains")
                : Array(Set(domains)).sorted().joined(separator: ", ")
            findings.append(
                ProxyAuditFinding(
                    kind: .supplemental,
                    text: String(
                        format: String(
                            localized:
                                "Domain-scoped proxy entries exist for %@; they apply only to those domains."),
                        label)))
        }

        if servicesCount > 0 {
            findings.append(
                ProxyAuditFinding(
                    kind: .perApp,
                    text: String(
                        format: String(
                            localized:
                                "The proxy dictionary includes %lld per-app entries. Their identifiers are private to the system; this audit counts them but does not interpret them."
                        ), servicesCount)))
        }

        return ProxyAuditReport(
            generatedAt: now, settings: settings, scoped: scoped, supplemental: supplemental,
            servicesCount: servicesCount, pacProbe: pacProbe, findings: findings)
    }

    private static func pacProbeText(_ probe: ProxyPACProbeOutcome) -> String {
        if let error = probe.error {
            return String(
                format: String(
                    localized:
                        "The PAC URL could not be fetched (%@). No conclusion about its content can be drawn."
                ), error)
        }
        guard let status = probe.statusCode else {
            return String(
                localized: "The PAC URL response had no HTTP status. Its content was not judged.")
        }
        guard status == 200 else {
            return String(
                format: String(
                    localized:
                        "The PAC URL returned HTTP %lld. Apps that rely on this PAC may not get proxy settings."
                ), status)
        }
        let bytes = probe.byteCount ?? 0
        if probe.containsFindProxyForURL == true {
            return String(
                format: String(
                    localized:
                        "The PAC URL returned HTTP 200 (%lld bytes) and the text contains FindProxyForURL. The script was not executed, so which proxy it selects is not known."
                ), bytes)
        }
        if probe.truncated {
            return String(
                format: String(
                    localized:
                        "The PAC URL returned HTTP 200; only the first %lld bytes were read and they do not contain FindProxyForURL. The script was not executed."
                ), bytes)
        }
        return String(
            format: String(
                localized:
                    "The PAC URL returned HTTP 200 (%lld bytes), but the text does not contain FindProxyForURL. The script was not executed; this does not prove it is invalid."
            ), bytes)
    }
}
