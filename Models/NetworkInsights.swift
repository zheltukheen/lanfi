import Foundation
import LanFiCore

/// WiFi Explorer Pro 3.11-style Network Insights: one plain-language answered
/// question per card instead of a flat issue list — is it secure, is the signal
/// usable, is the channel shared, is the primary channel consistently busy —
/// plus the Wi-Fi 7 multi-link detail.
///
/// Every claim is computed from the scan the user is looking at or from the
/// repeated utilization samples already collected. A single scan is never
/// called "consistently busy", and a network without BSS Load says so instead of
/// guessing.
struct NetworkInsights: Equatable {
    enum Tone: String, Equatable {
        case good
        case info
        case warning
        case critical
    }

    enum Kind: String, CaseIterable {
        case security
        case signal
        case overlap
        case busyPrimary
        case multiLink
    }

    struct Insight: Identifiable, Equatable {
        let kind: Kind
        let tone: Tone
        let title: String
        let detail: String

        var id: String { kind.rawValue }
    }

    let insights: [Insight]

    /// Cards that ask the user to act, for the section badge.
    var attentionCount: Int {
        insights.filter { $0.tone == .warning || $0.tone == .critical }.count
    }
}

enum NetworkInsightBuilder {
    /// A utilization sample at or above this share counts as busy.
    static let busyUtilizationPercent = 60
    /// Fewer samples than this cannot show a pattern, only a moment.
    static let minimumBusySamples = 5
    /// At least this share of samples must be busy to call the channel
    /// consistently busy.
    static let busyShare = 0.6

    static func build(
        network: NetworkModel,
        metrics: NetworkMetrics?,
        utilizationSamples: [Int],
        peers: [NetworkModel] = []
    ) -> NetworkInsights {
        var insights: [NetworkInsights.Insight] = [security(network), signal(network)]
        if let metrics {
            insights.append(overlap(network, metrics: metrics, peers: peers))
        }
        insights.append(busyPrimary(network, samples: utilizationSamples))
        if let multiLink = multiLink(network) { insights.append(multiLink) }
        return NetworkInsights(insights: insights)
    }

    // MARK: - Security

    private static func security(_ network: NetworkModel) -> NetworkInsights.Insight {
        let lower = network.security.lowercased()
        var tone = NetworkInsights.Tone.good
        var title = String(localized: "Secured")
        var lines: [String] = []

        if lower.contains("open") {
            tone = .critical
            title = String(localized: "Open network")
            lines.append(
                String(
                    localized:
                        "Traffic on this BSSID is not encrypted. Avoid signing in or sending sensitive data."
                ))
        } else if lower.contains("wep") {
            tone = .critical
            title = String(localized: "WEP encryption")
            lines.append(
                String(localized: "WEP can be cracked in minutes. Upgrade the access point."))
        } else if lower.contains("wpa ") {
            tone = .warning
            title = String(localized: "Legacy WPA")
            lines.append(String(localized: "WPA with TKIP is deprecated. Use WPA2 or WPA3."))
        }

        if !network.security.isEmpty {
            lines.insert(
                String(format: String(localized: "Encryption: %@."), network.security), at: 0)
        }

        // WPA3 v4.0 formalises PSK/SAE and EAP on one BSS; such a network keeps
        // a fallback for older clients, which the card states plainly.
        if lower.contains("mixed") || lower.contains("transition") {
            lines.append(
                String(
                    localized:
                        "This BSS mixes older and WPA3 clients, so a fallback path stays open."
                ))
        }

        if network.wpsEnabled == true {
            if tone == .good { tone = .warning }
            lines.append(
                String(
                    localized:
                        "WPS is enabled, which weakens the passphrase against brute force."))
        }

        if network.pmfRequired == false,
            lower.contains("wpa2") || lower.contains("wpa3")
        {
            lines.append(
                String(localized: "PMF is not required, so management frames are unprotected."))
        }

        return NetworkInsights.Insight(
            kind: .security, tone: tone, title: title, detail: lines.joined(separator: " "))
    }

    // MARK: - Signal

    private static func signal(_ network: NetworkModel) -> NetworkInsights.Insight {
        let tone: NetworkInsights.Tone
        let title: String
        let detail: String
        if network.signal >= -67 {
            tone = .good
            title = String(localized: "Strong signal")
            detail = String(
                format: String(localized: "Signal %lld dBm is strong enough for voice and video."),
                network.signal)
        } else if network.signal > -75 {
            tone = .warning
            title = String(localized: "Marginal signal")
            detail = String(
                format: String(localized: "Signal %lld dBm is below -67 dBm; voice and video may stutter."),
                network.signal)
        } else {
            tone = .critical
            title = String(localized: "Weak signal")
            detail = String(
                format: String(localized: "Signal %lld dBm is below -75 dBm; expect retries and low rates."),
                network.signal)
        }
        var text = detail
        if let snr = network.snr {
            text += " " + String(format: String(localized: "SNR %lld dB."), snr)
        }
        return NetworkInsights.Insight(kind: .signal, tone: tone, title: title, detail: text)
    }

    // MARK: - Channel overlap

    private static func overlap(
        _ network: NetworkModel, metrics: NetworkMetrics, peers: [NetworkModel]
    ) -> NetworkInsights.Insight {
        let width = max(20, network.channelWidthMHz)
        guard metrics.overlappingCount > 0 else {
            return NetworkInsights.Insight(
                kind: .overlap,
                tone: .good,
                title: String(localized: "No channel overlap"),
                detail: String(
                    format: String(
                        localized: "No other AP in this scan overlaps the %lld MHz on channel %lld."),
                    width, network.channel))
        }

        let strongest =
            peers
            .filter { $0.id != network.id && NetworkAnalyzer.overlapFraction(network, $0) > 0 }
            .max { $0.signal < $1.signal }
        let name = strongest?.displaySSID ?? String(localized: "an unnamed BSSID")
        let strongestRSSI = strongest?.signal ?? network.signal
        let tone: NetworkInsights.Tone =
            metrics.overlappingCount >= 4 || metrics.coChannelCount >= 2 ? .critical : .warning
        return NetworkInsights.Insight(
            kind: .overlap,
            tone: tone,
            title: String(localized: "Channel overlap"),
            detail: String(
                format: String(
                    localized:
                        "%lld APs overlap channel %lld; %lld share the same primary channel. Strongest: %@ at %lld dBm."
                ),
                metrics.overlappingCount, network.channel, metrics.coChannelCount, name,
                strongestRSSI))
    }

    // MARK: - Busy primary channel

    private static func busyPrimary(
        _ network: NetworkModel, samples: [Int]
    ) -> NetworkInsights.Insight {
        let title = String(localized: "Busy primary channel")
        if samples.isEmpty {
            guard let current = network.channelUtilization else {
                return NetworkInsights.Insight(
                    kind: .busyPrimary,
                    tone: .info,
                    title: title,
                    detail: String(
                        localized:
                            "This BSSID does not advertise channel utilization (BSS Load), so the primary channel's busy share cannot be judged."
                    ))
            }
            return NetworkInsights.Insight(
                kind: .busyPrimary,
                tone: .info,
                title: title,
                detail: String(
                    format: String(
                        localized:
                            "One utilization sample (%lld%%). Keep scanning to see whether the primary channel stays busy."
                    ),
                    current))
        }

        guard samples.count >= minimumBusySamples else {
            return NetworkInsights.Insight(
                kind: .busyPrimary,
                tone: .info,
                title: title,
                detail: String(
                    format: String(
                        localized:
                            "Not enough repeated samples yet (%lld of %lld). Latest utilization %lld%%."
                    ),
                    samples.count, minimumBusySamples, samples.last ?? 0))
        }

        let busyCount = samples.filter { $0 >= busyUtilizationPercent }.count
        let median = median(samples)
        if Double(busyCount) / Double(samples.count) >= busyShare {
            return NetworkInsights.Insight(
                kind: .busyPrimary,
                tone: .warning,
                title: title,
                detail: String(
                    format: String(
                        localized:
                            "%lld of %lld samples reported at least %lld%% utilization (median %lld%%); the primary channel is consistently busy."
                    ),
                    busyCount, samples.count, busyUtilizationPercent, median))
        }
        return NetworkInsights.Insight(
            kind: .busyPrimary,
            tone: .good,
            title: title,
            detail: String(
                format: String(
                    localized:
                        "Median utilization %lld%% across %lld samples; the primary channel is not consistently busy."
                ),
                median, samples.count))
    }

    // MARK: - Wi-Fi 7 multi-link

    private static func multiLink(_ network: NetworkModel) -> NetworkInsights.Insight? {
        if let info = MLOInfo.parse(
            elements: network.informationElements, widthMHz: network.channelWidthMHz)
        {
            var facts: [String] = []
            if let apMLD = info.apMLD {
                facts.append(String(format: String(localized: "AP MLD: %@"), apMLD))
            }
            facts.append(
                String(format: String(localized: "Links advertised: %lld"), info.links.count))
            facts.append(
                String(
                    format: String(localized: "Links with a BSSID: %lld"),
                    info.links.filter { $0.bssid != nil }.count))
            facts.append(
                info.is320MHz
                    ? String(localized: "320 MHz supported") : String(localized: "No 320 MHz"))
            return NetworkInsights.Insight(
                kind: .multiLink,
                tone: .good,
                title: String(localized: "Wi-Fi 7 multi-link"),
                detail: facts.joined(separator: " · "))
        }

        guard network.generation == .mode11be else { return nil }
        return NetworkInsights.Insight(
            kind: .multiLink,
            tone: .info,
            title: String(localized: "Wi-Fi 7 multi-link"),
            detail: String(
                localized:
                    "This BSSID advertises EHT but carries no Multi-Link element. macOS scan results omit per-link BSSIDs; capture beacons in monitor mode to assemble the link set."
            ))
    }

    private static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }
}
