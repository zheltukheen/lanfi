import Foundation

/// The report's checks, built from one captured snapshot and the four probe
/// results. It is a pure function of those inputs: the wording, the order and
/// the scoring can be tested without a radio or a network, and `run()` is left
/// with orchestration only.
enum DiagnosticCheckBuilder {
    static func checks(
        snapshot: LinkSnapshot,
        gateway: PingResult?,
        dns: DNSResult?,
        http: HTTPResult?,
        latency: PingResult?,
        elapsedMilliseconds: Int,
        publicHost: String
    ) -> [DiagnosticCheck] {
        let router = snapshot.router
        // The captive-portal endpoint answering `Success` proves the whole
        // path (gateway, WAN, DNS, TLS) works. ICMP is optional on many
        // networks and VPNs, so an unanswered ping must not turn a working
        // connection red.
        let webVerified = http.map { $0.statusCode == 200 && $0.bodyPrefix.contains("Success") } ?? false

        let gatewayStatus: DiagnosticStatus
        if let gateway {
            gatewayStatus = webVerified ? .pass : DiagnosticScoring.latencyStatus(gateway)
        } else {
            gatewayStatus = .warning
        }

        let latencyStatus: DiagnosticStatus
        if let latency {
            latencyStatus = webVerified ? .pass : DiagnosticScoring.latencyStatus(latency)
        } else {
            latencyStatus = webVerified ? .pass : .fail
        }

        var checks: [DiagnosticCheck] = []

        checks.append(
            check(
                id: "wifi-interface",
                title: "Wi-Fi interface",
                category: .link,
                status: snapshot.interfaceName == nil ? .fail : (snapshot.powerOn ? .pass : .fail),
                value: snapshot.interfaceName ?? "No interface",
                detail: snapshot.powerOn ? "Radio is powered on" : "Wi-Fi radio is off or unavailable"
            )
        )

        checks.append(
            check(
                id: "wifi-link",
                title: "Link state",
                category: .link,
                status: snapshot.isConnected ? .pass : .fail,
                value: snapshot.isConnected
                    ? (snapshot.ssid ?? snapshot.bssid ?? String(localized: "Connected"))
                    : String(localized: "Not connected"),
                detail: snapshot.bssid.map { "BSSID \($0)" }
                    ?? (snapshot.isConnected
                        ? String(localized: "Associated; the name needs Location access.")
                        : String(localized: "No active association"))
            )
        )

        if let rssi = snapshot.rssi {
            checks.append(
                check(
                    id: "wifi-signal",
                    title: "Signal strength",
                    category: .link,
                    status: DiagnosticScoring.signalStatus(rssi: rssi),
                    value: "\(rssi) dBm",
                    detail: snapshot.snr.map { "SNR \($0) dB" } ?? "Noise floor unavailable"
                )
            )
        } else {
            checks.append(
                check(
                    id: "wifi-signal",
                    title: "Signal strength",
                    category: .link,
                    status: .warning,
                    value: "Unavailable",
                    detail: "Location permission may be required to read RSSI"
                )
            )
        }

        if let snr = snapshot.snr {
            checks.append(
                check(
                    id: "wifi-snr",
                    title: "SNR headroom",
                    category: .link,
                    status: snr >= 25 ? .pass : (snr >= 15 ? .warning : .fail),
                    value: "\(snr) dB",
                    detail:
                        "RSSI \(snapshot.rssi.map(String.init) ?? "—") dBm · noise \(snapshot.noise.map(String.init) ?? "—") dBm",
                    recommendation: snr < 25
                        ? "Move closer to the AP, switch to a less congested channel, or use 5/6 GHz."
                        : nil
                )
            )
        }

        checks.append(
            check(
                id: "ipv6",
                title: "IPv6 address",
                category: .network,
                status: snapshot.ipv6Addresses.isEmpty ? .warning : .pass,
                value: snapshot.ipv6Addresses.first ?? "No IPv6 address",
                detail: snapshot.ipv6Addresses.isEmpty
                    ? "The interface has no IPv6 address; IPv4-only connectivity may be intentional."
                    : "\(snapshot.ipv6Addresses.count) IPv6 address(es) configured",
                recommendation: snapshot.ipv6Addresses.isEmpty
                    ? "Enable IPv6 on the router or interface if the network is expected to provide it."
                    : nil
            )
        )

        checks.append(
            check(
                id: "wifi-security",
                title: "Security mode",
                category: .security,
                status: DiagnosticScoring.securityStatus(snapshot.security),
                value: snapshot.security ?? "Unknown",
                detail: securityDetail(snapshot.security),
                recommendation: DiagnosticScoring.securityStatus(snapshot.security) == .pass
                    ? nil : "Use WPA3 (or WPA2/WPA3 transition) with PMF where supported."
            )
        )

        checks.append(
            check(
                id: "ipv4",
                title: "IPv4 address",
                category: .network,
                status: snapshot.primaryIPv4 == nil ? .fail : .pass,
                value: snapshot.primaryIPv4 ?? "No address",
                detail: snapshot.ipv6Addresses.isEmpty
                    ? "No IPv6 address" : "IPv6: \(snapshot.ipv6Addresses.prefix(2).joined(separator: ", "))"
            )
        )

        checks.append(
            check(
                id: "gateway",
                title: "Default gateway",
                category: .network,
                status: gatewayStatus,
                value: router ?? "Not found",
                detail: gatewayDetail(gateway, router: router, webVerified: webVerified),
                recommendation: gateway == nil
                    ? "Check the default route and the router's LAN interface." : nil
            )
        )

        checks.append(
            check(
                id: "dns",
                title: "DNS resolution",
                category: .dns,
                status: dns == nil ? .fail : (dns!.milliseconds > 800 ? .warning : .pass),
                value: dns?.addresses.first ?? "Resolution failed",
                detail: dns.map { "\($0.milliseconds) ms · \($0.addresses.count) address(es)" }
                    ?? "captive.apple.com did not resolve",
                recommendation: dns == nil
                    ? "Check DNS server configuration and try a public resolver." : nil
            )
        )

        let internetStatus: DiagnosticStatus
        let portalHost =
            http?.statusCode == 200
            && http?.bodyPrefix.contains("Success") == false
            && http?.finalURL?.host != "captive.apple.com"
        if let http {
            if http.statusCode == 200, http.bodyPrefix.contains("Success") {
                internetStatus = .pass
            } else if portalHost {
                // A 200 whose body is a sign-in page, or whose redirect left
                // captive.apple.com, is a captive portal. It used to be a mere
                // warning, so the verdict still said "Everything looks fine"
                // while every request was being intercepted.
                internetStatus = .fail
            } else if http.statusCode > 0 {
                internetStatus = .warning
            } else {
                internetStatus = .fail
            }
        } else {
            internetStatus = .fail
        }
        checks.append(
            check(
                id: "internet",
                title: "Internet / captive portal",
                category: .internet,
                status: internetStatus,
                value: portalHost
                    ? "Captive portal"
                    : (http.map { "HTTP \($0.statusCode)" } ?? "No response"),
                detail: portalHost
                    ? "Sign-in page at \(http?.finalURL?.host ?? "the network") · this Mac is not online yet"
                    : (http.map {
                        "\($0.milliseconds) ms · \($0.finalURL?.host ?? "captive.apple.com")"
                    } ?? "HTTPS check did not complete")
            )
        )

        checks.append(
            check(
                id: "latency",
                title: "Public latency",
                category: .performance,
                status: latencyStatus,
                value: latency?.averageMilliseconds.map { String(format: "%.0f ms", $0) }
                    ?? (webVerified ? "\(http?.milliseconds ?? 0) ms HTTPS" : "Unreachable"),
                detail: latencyDetail(
                    latency, publicHost: publicHost, webVerified: webVerified,
                    httpMilliseconds: http?.milliseconds),
                recommendation: webVerified
                    ? nil
                    : (latency == nil || (latency?.packetLossPercent ?? 0) > 0
                        ? "Check the WAN link, router load and Wi-Fi retries; packet loss is not normal."
                        : nil)
            )
        )

        if snapshot.dnsServers.isEmpty {
            checks.append(
                check(
                    id: "dns-servers",
                    title: "Configured DNS servers",
                    category: .dns,
                    status: .warning,
                    value: "None",
                    detail: "macOS did not report a DNS server"
                )
            )
        }

        checks.append(
            check(
                id: "duration",
                title: "Diagnostic run",
                category: .performance,
                status: .pass,
                value: "\(elapsedMilliseconds) ms",
                detail: "Wi-Fi link, gateway, DNS, HTTPS and latency"
            )
        )

        return checks
    }

    private static func check(
        id: String,
        title: String,
        category: DiagnosticCategory,
        status: DiagnosticStatus,
        value: String,
        detail: String,
        recommendation: String? = nil
    ) -> DiagnosticCheck {
        DiagnosticCheck(
            id: id,
            title: title,
            category: category,
            status: status,
            value: value,
            detail: detail,
            durationMilliseconds: nil,
            recommendation: recommendation
        )
    }

    private static func gatewayDetail(
        _ ping: PingResult?, router: String?, webVerified: Bool
    ) -> String {
        guard router != nil else { return "No default route" }
        guard let ping, (ping.received > 0 || !webVerified) else {
            return webVerified
                ? "ICMP did not answer, but DNS and HTTPS reach the internet."
                : "Gateway did not answer ICMP"
        }
        if ping.received == 0 {
            return "Gateway did not answer ICMP"
        }
        return
            "\(String(format: "%.0f", ping.averageMilliseconds ?? 0)) ms · loss \(String(format: "%.0f", ping.packetLossPercent))%"
    }

    private static func latencyDetail(
        _ ping: PingResult?, publicHost: String, webVerified: Bool,
        httpMilliseconds: Int?
    ) -> String {
        guard let ping, ping.received > 0 else {
            if webVerified {
                return
                    "\(publicHost) did not answer ICMP · HTTPS completed in \(httpMilliseconds ?? 0) ms"
            }
            return ping.map {
                "loss \(String(format: "%.0f", $0.packetLossPercent))% · ICMP did not answer"
            } ?? "\(publicHost) did not respond"
        }
        let icmp =
            "loss \(String(format: "%.0f", ping.packetLossPercent))% · jitter \(String(format: "%.1f", ping.standardDeviationMilliseconds ?? 0)) ms"
        guard webVerified else { return icmp }
        return "\(icmp) · HTTPS also works, so ICMP may be filtered"
    }

    private static func securityDetail(_ security: String?) -> String {
        guard let security else { return "Security mode unavailable" }
        let lower = security.lowercased()
        if lower.contains("open") { return "Open network — traffic is unencrypted" }
        if lower.contains("wep") { return "WEP is cryptographically broken" }
        if lower.contains("wpa3") || lower.contains("owe") { return "Modern security" }
        if lower.contains("wpa2") { return "WPA2 — acceptable, WPA3 preferred" }
        return "Legacy or unknown security"
    }
}
