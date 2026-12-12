import Foundation
import LanFiCore

/// Builds a block-oriented protocol profile from a scan result. The analyzer is
/// deliberately independent of CoreWLAN and SwiftUI so every branch can be
/// unit tested with fixtures.
enum ProtocolAnalyzer {

    static func profile(for network: NetworkModel, metrics: NetworkMetrics?) -> ProtocolProfile {
        let radio = radioBlock(network)
        let operation = channelOperationBlock(network)
        let eht = ehtBlock(network)
        let security = securityBlock(network)
        let mobility = mobilityBlock(network)
        let spectrum = spectrumBlock(network, metrics: metrics)
        let format = formatBlock(network)
        let vendor = vendorBlock(network)

        let blocks = [radio, operation, eht, security, spectrum, mobility, format, vendor]
        let warnings = blocks.flatMap { block in
            block.facts
                .filter { $0.status == .critical || $0.status == .warning }
                .map { "\(block.title): \($0.label) — \($0.value)" }
        }

        return ProtocolProfile(
            networkId: network.id,
            title: network.displaySSID,
            subtitle: network.bssid.isEmpty ? "No BSSID" : network.bssid,
            formatLine: [
                network.band.label,
                network.generation.label,
                network.channelWidthLabel == "-" ? nil : "\(network.channelWidthLabel) MHz",
                network.security,
            ].compactMap { $0 }.joined(separator: " · "),
            decoderNote: ProtocolDecoderVersion.note(for: network.generation),
            band: network.band,
            blocks: blocks,
            warnings: warnings
        )
    }

    static func coverage(for networks: [NetworkModel]) -> ProtocolCoverage {
        guard !networks.isEmpty else { return .empty }

        var bandCounts: [String: Int] = [:]
        var generationCounts: [String: Int] = [:]
        var securityCounts: [String: Int] = [:]
        var sixGHz = 0
        var wiFi7 = 0
        var pmf = 0
        var wps = 0
        var fastTransition = 0
        var open = 0
        var critical = 0
        // Overlap is only meaningful inside one band, and grouping once keeps
        // the scan linear in practice instead of comparing every AP with every
        // other AP for each row.
        let networksByBand = Dictionary(grouping: networks, by: \.band)

        for network in networks {
            bandCounts[network.band.label, default: 0] += 1
            generationCounts[network.generation.label, default: 0] += 1
            securityCounts[network.security, default: 0] += 1

            if network.band == .band6 { sixGHz += 1 }
            if network.generation == .mode11be { wiFi7 += 1 }
            if network.pmfRequired == true { pmf += 1 }
            if network.wpsEnabled == true { wps += 1 }
            if network.fastTransition == true { fastTransition += 1 }
            if network.security.lowercased().contains("open") { open += 1 }

            let metrics = NetworkAnalyzer.metricsFor(network, among: networksByBand[network.band] ?? [])
            if metrics.securityScore < 40 || metrics.qualityScore < 30 { critical += 1 }
        }

        return ProtocolCoverage(
            networkCount: networks.count,
            bandCounts: bandCounts,
            generationCounts: generationCounts,
            securityCounts: securityCounts,
            sixGHzCount: sixGHz,
            wiFi7Count: wiFi7,
            pmfCount: pmf,
            wpsCount: wps,
            fastTransitionCount: fastTransition,
            openCount: open,
            criticalCount: critical
        )
    }

    // MARK: - Blocks

    private static func radioBlock(_ network: NetworkModel) -> ProtocolBlock {
        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "generation",
                label: "PHY generation",
                value: network.generation.label,
                detail: generationDetail(network.generation),
                status: network.generation == .unknown ? .unknown : .good
            ),
            ProtocolFact(
                id: "band",
                label: "Band",
                value: network.band.label,
                detail: network.isDFSChannel ? "DFS channel — CAC may be required" : nil,
                status: network.band == .unknown ? .unknown : .info
            ),
            ProtocolFact(
                id: "channel",
                label: "Channel / width",
                value: "\(network.channel) · \(network.channelWidthLabel) MHz",
                detail: network.centerFrequency.map { "Center \($0) MHz" },
                status: network.channel > 0 ? .info : .unknown
            ),
            ProtocolFact(
                id: "rate",
                label: "Estimated PHY rate",
                value: network.maxRateLabel == "-" ? "Not advertised" : "\(network.maxRateLabel) Mbps",
                detail: network.ratesEstimated ? "Estimated from PHY and width" : nil,
                status: network.maxRate == nil ? .unknown : .info
            ),
            ProtocolFact(
                id: "streams",
                label: "Spatial streams",
                value: network.streams.map(String.init) ?? "Not advertised",
                detail: network.streams == nil ? "Requires HT/VHT/HE capabilities IE" : nil,
                status: network.streams == nil ? .unknown : .good
            ),
        ]

        let audit = InformationElementAudit.summary(for: network.informationElements)
        if audit.total > 0 {
            facts.append(
                ProtocolFact(
                    id: "ie-audit",
                    label: "Information elements",
                    value: audit.valueText,
                    detail: audit.detailText,
                    status: audit.hasDefect ? .warning : .good
                ))
        }

        if let country = network.countryCode {
            facts.append(ProtocolFact(id: "country", label: "Regulatory domain", value: country))
        }

        let features = detectedFeatures(network)
        if !features.isEmpty {
            facts.append(
                ProtocolFact(
                    id: "features",
                    label: "Detected capabilities",
                    value: features.map { String(localized: "\($0)") }.joined(separator: ", "),
                    status: .good
                )
            )
        }

        return ProtocolBlock(
            id: "radio",
            title: "Radio capabilities",
            subtitle: "What the radio says it can do: generation, band and streams",
            systemImage: "antenna.radiowaves.left.and.right",
            facts: facts,
            status: network.channel > 0 ? .good : .unknown
        )
    }

    /// The operation block is separate from the capabilities block on purpose:
    /// a capability IE says what the radio supports, an operation IE says what
    /// the BSS uses now. Mixing them let a 160 MHz-capable AP read as a
    /// 160 MHz BSS.
    private static func channelOperationBlock(_ network: NetworkModel) -> ProtocolBlock {
        let audit = ChannelWidthAudit.inspect(
            elements: network.informationElements,
            band: widthBand(network.band))

        let operatingValue =
            audit.effectiveMHz.map { "\($0) MHz" }
            ?? (audit.eightPlusEight ? "80+80 MHz" : "Not advertised")
        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "operating-width",
                label: "Operating width",
                value: operatingValue,
                detail: sourceText(audit.source),
                status: audit.effectiveMHz == nil
                    ? .unknown
                    : (audit.defects.isEmpty ? .good : .warning)
            ),
            ProtocolFact(
                id: "reported-width",
                label: "Reported by macOS",
                value: network.channelWidthMHz > 0 ? "\(network.channelWidthMHz) MHz" : "Not reported",
                detail: "CoreWLAN stops at 160 MHz and does not decode operation elements",
                status: network.channelWidthMHz > 0 ? .info : .unknown
            ),
            ProtocolFact(
                id: "ht-width",
                label: "HT width",
                value: audit.htWidthMHz.map { "\($0) MHz" } ?? "Not advertised",
                status: audit.htWidthMHz == nil ? .unknown : .info
            ),
            ProtocolFact(
                id: "vht-width",
                label: "VHT width",
                value: audit.eightPlusEight ? "80+80 MHz" : (audit.vhtWidthMHz.map { "\($0) MHz" } ?? "Not advertised"),
                status: audit.vhtWidthMHz == nil && !audit.eightPlusEight ? .unknown : .info
            ),
            ProtocolFact(
                id: "he-width",
                label: "6 GHz width (HE)",
                value: audit.heSixGHzWidthMHz.map { "\($0) MHz" } ?? "Not advertised",
                status: audit.heSixGHzWidthMHz == nil ? .unknown : .info
            ),
            ProtocolFact(
                id: "eht-width",
                label: "EHT width",
                value: audit.ehtWidthMHz.map { "\($0) MHz" } ?? "Not advertised",
                status: audit.ehtWidthMHz == nil ? .unknown : .info
            ),
        ]

        facts.append(
            ProtocolFact(
                id: "width-consistency",
                label: "Width consistency",
                value: audit.defects.isEmpty
                    ? String(localized: "Consistent")
                    : String(format: String(localized: "%lld contradictions"), audit.defects.count),
                detail: audit.defects.isEmpty
                    ? "Each operation element agrees with the one below it"
                    : audit.defects.map { String(localized: "\($0.text)") }.joined(separator: "; "),
                status: audit.defects.isEmpty ? .good : .warning
            ))

        let status: ProtocolFactStatus =
            audit.defects.isEmpty
            ? (audit.effectiveMHz == nil ? .unknown : .good)
            : .warning

        return ProtocolBlock(
            id: "operation",
            title: "Channel operation",
            subtitle: "The width the BSS uses now, from the HT, VHT, HE and EHT operation elements",
            systemImage: "arrow.left.and.right",
            facts: facts,
            status: status
        )
    }

    private static func widthBand(_ band: WiFiBand) -> ChannelWidthAudit.Band {
        switch band {
        case .band24: return .band24
        case .band5: return .band5
        case .band6: return .band6
        case .unknown: return .unknown
        }
    }

    /// What the effective width was read from. `nil` means no operation element
    /// supplied one, so LanFi says so instead of copying the OS field.
    private static func sourceText(_ source: ChannelWidthAudit.Source?) -> String? {
        switch source {
        case .eht?: return "Decoded from the EHT Operation element"
        case .he6GHz?: return "Decoded from the 6 GHz Operation Information field"
        case .vht?: return "Decoded from the VHT Operation element"
        case .ht?: return "Decoded from the HT Operation element and its secondary channel offset"
        case .legacy?: return "No HT operation element: a legacy BSS is 20 MHz"
        case nil: return "No operation element reports a width"
        }
    }

    private static func ehtBlock(_ network: NetworkModel) -> ProtocolBlock {
        let ehtElements = network.informationElements.filter { element in
            let name = element.name.lowercased()
            return name.contains("eht") || name.contains("multi-link") || name.contains("mlo")
                || name.contains("320")
        }
        let isWiFi7 = network.generation == .mode11be
        let hasEHT = isWiFi7 || !ehtElements.isEmpty
        let mloElement = ehtElements.contains { $0.name.lowercased().contains("multi-link") }
        let ehtOperation = ehtElements.first { $0.name.localizedCaseInsensitiveContains("EHT Operation") }
        let reports320 =
            network.channelWidthMHz >= 320
            || (ehtOperation?.summary.localizedCaseInsensitiveContains("320 MHz") ?? false)
        let puncturing = EHTPuncturing.parse(elements: network.informationElements)
        let puncturingValue: String
        let puncturingDetail: String
        let puncturingStatus: ProtocolFactStatus
        if let puncturing, puncturing.bitmapPresent {
            if puncturing.puncturedSubchannels.isEmpty {
                puncturingValue = "None"
                puncturingDetail = "Disabled subchannel bitmap present, no subchannels punctured"
                puncturingStatus = .good
            } else {
                puncturingValue = puncturing.puncturedSubchannels.map(String.init).joined(separator: ", ")
                puncturingDetail = String(
                    format: String(
                        localized:
                            "Punctured 20 MHz subchannels (from lowest frequency, of %lld); AP avoids them due to interference"
                    ),
                    puncturing.validSubchannelCount)
                puncturingStatus = .info
            }
        } else {
            puncturingValue = "Not reported"
            puncturingDetail = "EHT Operation carries no disabled subchannel bitmap"
            puncturingStatus = .unknown
        }
        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "wifi7",
                label: "Wi-Fi 7 / EHT",
                value: hasEHT ? "Advertised" : "Not advertised",
                detail: isWiFi7 ? "11be PHY reported by CoreWLAN" : nil,
                status: hasEHT ? .good : .unknown
            ),
            ProtocolFact(
                id: "eht-ie",
                label: "EHT information elements",
                value: ehtElements.isEmpty ? "None decoded" : "\(ehtElements.count) decoded",
                detail: ehtElements.map(\.name).prefix(3).joined(separator: ", "),
                status: ehtElements.isEmpty ? .unknown : .info
            ),
            ProtocolFact(
                id: "mlo",
                label: "Multi-link operation",
                value: mloElement ? "ML IE decoded" : "Not exposed by CoreWLAN",
                detail: mloElement
                    ? "Multi-Link element present; open a monitor capture in Offline packet analysis for the full link set (MLO groups)"
                    : "macOS scan APIs do not report MLO link sets; capture beacons in monitor mode and open them in Offline packet analysis",
                status: mloElement ? .info : .unknown
            ),
            ProtocolFact(
                id: "width320",
                label: "320 MHz",
                value: reports320 ? "Reported" : "Not reported",
                detail: reports320
                    ? "EHT Operation or CoreWLAN reports 320 MHz"
                    : "CoreWLAN width: \(network.channelWidthLabel) MHz",
                status: reports320 ? .good : .unknown
            ),
            ProtocolFact(
                id: "puncturing",
                label: "Preamble puncturing",
                value: puncturingValue,
                detail: puncturingDetail,
                status: puncturingStatus
            ),
        ]
        if network.band == .band6 {
            facts.append(
                ProtocolFact(
                    id: "six",
                    label: "6 GHz operation",
                    value: "Yes",
                    detail: "Preferred scanning channels and AFC may apply",
                    status: .good
                )
            )
        }
        return ProtocolBlock(
            id: "eht",
            title: "Wi-Fi 7 & MLO",
            subtitle: "EHT capabilities, 320 MHz and multi-link visibility",
            systemImage: "wifi.router",
            facts: facts,
            status: hasEHT ? .good : .unknown
        )
    }

    private static func securityBlock(_ network: NetworkModel) -> ProtocolBlock {
        let security = network.security.lowercased()
        let isOpen = security.contains("open")
        let isWEP = security.contains("wep")
        let isLegacyWPA = security.contains("wpa ") || security == "wpa"

        let securityStatus: ProtocolFactStatus =
            isOpen || isWEP ? .critical : (isLegacyWPA || network.wpsEnabled == true ? .warning : .good)

        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "mode",
                label: "Security mode",
                value: network.security,
                detail: isOpen ? "Traffic is unencrypted" : nil,
                status: securityStatus
            ),
            ProtocolFact(
                id: "pmf",
                label: "Management frame protection",
                value: pmfLabel(network.pmfRequired),
                detail: network.pmfRequired == true
                    ? "802.11w required — robust management frames"
                    : "PMF is optional or not advertised",
                status: network.pmfRequired == true ? .good : .info
            ),
            ProtocolFact(
                id: "wps",
                label: "Wi-Fi Protected Setup",
                value: network.wpsEnabled == true
                    ? "Enabled" : (network.wps == "Unknown" ? "Not advertised" : "Disabled"),
                detail: network.wpsEnabled == true ? "WPS may allow brute-force attacks" : nil,
                status: network.wpsEnabled == true ? .warning : .good
            ),
            ProtocolFact(
                id: "fast-transition",
                label: "Fast transition (802.11r)",
                value: network.fastTransition == true ? "Supported" : "Not advertised",
                status: network.fastTransition == true ? .good : .info
            ),
            ProtocolFact(
                id: "enterprise",
                label: "Authentication",
                value: security.contains("enterprise")
                    ? "802.1X / Enterprise" : (security.contains("personal") ? "Personal PSK" : "Open / other"),
                status: .info
            ),
        ]

        if network.wpsEnabled == true, let wps = network.wps, !wps.isEmpty {
            facts.append(ProtocolFact(id: "wps-detail", label: "WPS details", value: wps, status: .warning))
        }

        // WPA3 Specification v4.0 (21 Oct 2026) formalises the combinations a
        // beacon can already show: PSK/SAE and EAP on one BSS, and per-device
        // credential provisioning. The audit names them instead of flattening
        // everything to "Personal" or "Enterprise".
        let isMixedSecurity = security.contains("mixed") || security.contains("transition")
        if isMixedSecurity {
            facts.append(
                ProtocolFact(
                    id: "mixed-security",
                    label: "Mixed security on one BSS",
                    value: network.security,
                    detail:
                        "WPA3 v4.0 (2026-10-21) allows PSK/SAE and 802.1X on the same BSS; a shared passphrase keeps the WPA2 downgrade path open.",
                    status: .warning))
        }
        if security.contains("wpa3") || security.contains("sae") || security.contains("owe") {
            facts.append(
                ProtocolFact(
                    id: "wpa3-spec",
                    label: "WPA3 specification",
                    value: "v4.0 (2026-10-21)",
                    detail:
                        "Adds UHR (Wi-Fi 8) security, PSK/SAE/EAP on one BSS and provisioning for per-device credentials.",
                    status: .info))
        }
        if security.contains("personal") || security.contains("sae") || security.contains("wpa3") {
            facts.append(
                ProtocolFact(
                    id: "per-device-credentials",
                    label: "Per-device credentials",
                    value: "Not visible in a scan",
                    detail:
                        "WPA3 v4.0 defines provisioning for per-device credentials; a beacon cannot say whether this BSS uses them, so LanFi does not claim it either way.",
                    status: .info))
        }
        if security.contains("enterprise") || security.contains("802.1x") {
            facts.append(
                ProtocolFact(
                    id: "post-quantum",
                    label: "Post-quantum (P802.11bt)",
                    value: "Not negotiated",
                    detail:
                        "P802.11bt (Draft 1.1 in ballot) adds PQC AKMs and hybrid key establishment. No beacon field reports PQC yet, so this is a readiness note, not a verdict on the network.",
                    status: .info))
        }

        // Wi-Fi 7 compatibility mode: the RSNE carries the subset every client
        // understands, and the override elements carry the real suites.
        let rsnOverrides = network.informationElements.filter {
            $0.name == "RSNE Override" || $0.name == "RSNE Override 2"
        }
        if let override = rsnOverrides.first {
            facts.append(
                ProtocolFact(
                    id: "rsn-override",
                    label: "RSN override",
                    value: override.summary,
                    detail: rsnOverrides.count > 1
                        ? "\(rsnOverrides.count) override elements: capable clients use these suites"
                        : "Capable clients use these suites; older clients see the base RSNE",
                    status: .info))
        }

        return ProtocolBlock(
            id: "security",
            title: "Security & trust",
            subtitle: "WPA mode, PMF, WPS and authentication",
            systemImage: "lock.shield",
            facts: facts,
            status: securityStatus
        )
    }

    private static func mobilityBlock(_ network: NetworkModel) -> ProtocolBlock {
        let hasRM = hasElement(network, nameContains: "RM Enabled")
        let hasBSS = hasSummary(network, contains: "BSS Transition")
        let hasFT = network.fastTransition == true

        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "ft",
                label: "802.11r Fast BSS Transition",
                value: hasFT ? "Supported" : "Not advertised",
                detail: "Speeds up roaming between access points",
                status: hasFT ? .good : .info
            ),
            ProtocolFact(
                id: "rm",
                label: "802.11k Radio Measurement",
                value: hasRM ? "Supported" : "Not advertised",
                detail: hasRM ? "Neighbor reports help clients choose APs" : nil,
                status: hasRM ? .good : .info
            ),
            ProtocolFact(
                id: "bss",
                label: "802.11v BSS Transition",
                value: hasBSS ? "Supported" : "Not advertised",
                detail: hasBSS ? "Network can steer clients between BSSIDs" : nil,
                status: hasBSS ? .good : .info
            ),
            ProtocolFact(
                id: "pmf-roam",
                label: "Protected roaming",
                value: network.pmfRequired == true ? "PMF required" : "PMF optional",
                status: network.pmfRequired == true ? .good : .info
            ),
        ]

        if hasSummary(network, contains: "TWT Responder") {
            facts.append(ProtocolFact(id: "twt", label: "Target Wake Time", value: "Supported", status: .good))
        }

        // Capability (TWT Responder) and operation (broadcast schedules) are
        // different claims: the schedule is advertised, who joins it is not.
        if let twt = TWTSchedule.parse(elements: network.informationElements) {
            if let required = twt.requiresTWT {
                facts.append(
                    ProtocolFact(
                        id: "twt-required",
                        label: "TWT Required",
                        value: required ? "Required by the AP" : "Not required",
                        detail: required
                            ? "The AP asks clients to use TWT before they join this BSS"
                            : nil,
                        status: .info))
            }
            if twt.broadcastSchedules.isEmpty {
                facts.append(
                    ProtocolFact(
                        id: "twt-broadcast",
                        label: "Broadcast TWT",
                        value: twt.individualOnly ? "Individual setup only" : "No broadcast schedule",
                        detail: "A beacon cannot show individual TWT agreements; they are negotiated per client",
                        status: .unknown))
            } else {
                for schedule in twt.broadcastSchedules.prefix(2) {
                    let interval = schedule.wakeIntervalMicroseconds.map(wakeIntervalText) ?? "not stated"
                    let duration = wakeIntervalText(schedule.minimumWakeDurationMicroseconds)
                    facts.append(
                        ProtocolFact(
                            id: "twt-schedule-\(schedule.id)",
                            label: schedule.isRestricted
                                ? "Restricted TWT \(schedule.id)" : "Broadcast TWT \(schedule.id)",
                            value: String(
                                format: String(localized: "Every %@, wake for %@"), interval, duration),
                            detail: schedule.persistsIndefinitely
                                ? String(localized: "Repeats until terminated")
                                : schedule.persistenceBeaconIntervals.map {
                                    String(
                                        format: String(
                                            localized: "Persists for %lld beacon intervals"), $0)
                                },
                            status: .info))
                }
            }
        }

        let status: ProtocolFactStatus = (hasFT || hasRM || hasBSS) ? .good : .info
        return ProtocolBlock(
            id: "mobility",
            title: "Roaming & mobility",
            subtitle: "802.11r / k / v and client steering",
            systemImage: "arrow.triangle.swap",
            facts: facts,
            status: status
        )
    }

    private static func spectrumBlock(_ network: NetworkModel, metrics: NetworkMetrics?) -> ProtocolBlock {
        let utilization = network.channelUtilization.map { "\($0)%" } ?? "Not advertised"
        let congestion = metrics?.congestionScore
        let overlap = metrics?.overlappingCount
        let snr = network.snr.map { "\($0) dB" } ?? "Not available"

        // No metrics means the scan never measured this AP, so the block says
        // "unknown" instead of claiming a clean spectrum it never saw.
        let status: ProtocolFactStatus
        if let congestion {
            if congestion < 40 {
                status = .critical
            } else if congestion < 65 {
                status = .warning
            } else {
                status = .good
            }
        } else {
            status = .unknown
        }

        let facts: [ProtocolFact] = [
            ProtocolFact(
                id: "rssi",
                label: "Signal / noise",
                value: "\(network.signal) dBm / \(network.noiseLabel) dBm",
                status: network.signal > -75 ? .good : .warning
            ),
            ProtocolFact(
                id: "snr", label: "SNR", value: snr, status: network.snr.map { $0 >= 25 ? .good : .warning } ?? .unknown
            ),
            ProtocolFact(
                id: "utilization",
                label: "Channel utilization",
                value: utilization,
                status: network.channelUtilization.map {
                    $0 > 70 ? .critical : ($0 > 50 ? .warning : .good)
                } ?? .unknown
            ),
            ProtocolFact(
                id: "congestion",
                label: "Congestion score",
                value: congestion.map(String.init) ?? "Not analyzed",
                detail: overlap.map { "\($0) overlapping APs" },
                status: status
            ),
            ProtocolFact(
                id: "overlap",
                label: "Co-channel / overlap",
                value: metrics.map { "\($0.coChannelCount) / \($0.overlappingCount)" } ?? "—",
                status: status
            ),
        ]

        return ProtocolBlock(
            id: "spectrum",
            title: "Spectrum & airtime",
            subtitle: "Signal quality, utilization and interference",
            systemImage: "waveform.path.ecg",
            facts: facts,
            status: status
        )
    }

    private static func formatBlock(_ network: NetworkModel) -> ProtocolBlock {
        var facts: [ProtocolFact] = [
            ProtocolFact(
                id: "format",
                label: "Network format",
                value: network.mode,
                detail: network.mode == "IBSS" ? "Peer-to-peer / ad-hoc network" : "Access-point infrastructure",
                status: .info
            ),
            ProtocolFact(
                id: "hidden",
                label: "SSID visibility",
                value: network.ssid.isEmpty ? "Hidden" : "Broadcast",
                detail: network.ssid.isEmpty ? "Hidden SSIDs are not a security control" : nil,
                status: network.ssid.isEmpty ? .warning : .good
            ),
            ProtocolFact(
                id: "bssid",
                label: "BSSID",
                value: network.bssid.isEmpty ? "Unavailable" : network.bssid,
                detail: network.bssid.isEmpty ? "Location permission may be required" : nil,
                status: network.bssid.isEmpty ? .warning : .info
            ),
            ProtocolFact(
                id: "type",
                label: "Reported type",
                value: network.type ?? network.mode,
                status: .info
            ),
            ProtocolFact(
                id: "clients",
                label: "Associated stations",
                value: network.clients.map(String.init) ?? network.stations.map(String.init) ?? "Not advertised",
                detail: "From BSS Load when the AP exposes it",
                status: .info
            ),
        ]

        if let code = network.countryCode {
            facts.append(ProtocolFact(id: "country-format", label: "Country", value: code))
        }

        return ProtocolBlock(
            id: "format",
            title: "Network format",
            subtitle: "Infrastructure, hidden, IBSS and client load",
            systemImage: "network",
            facts: facts,
            status: .info
        )
    }

    private static func vendorBlock(_ network: NetworkModel) -> ProtocolBlock {
        let vendorIEs = network.informationElements.filter { $0.name.contains("Vendor Specific") }
        let ieNames = network.informationElements.map(\.name)
        let hasHT = ieNames.contains { $0.contains("HT Capabilities") }
        let hasVHT = ieNames.contains { $0.contains("VHT Capabilities") }
        let hasHE = ieNames.contains { $0.contains("HE Capabilities") }
        let hasWMM = network.informationElements.contains { $0.summary.contains("WMM") }

        var features: [String] = []
        if hasHT { features.append("HT") }
        if hasVHT { features.append("VHT") }
        if hasHE { features.append("HE") }
        if hasWMM { features.append("WMM") }

        let facts: [ProtocolFact] = [
            ProtocolFact(
                id: "vendor", label: "Vendor", value: network.vendor, status: network.vendor == "-" ? .unknown : .info),
            ProtocolFact(
                id: "ies",
                label: "Information elements",
                value:
                    "\(network.ieCount ?? network.informationElements.count) IEs · \(network.ieTotalLength ?? 0) bytes",
                status: .info
            ),
            ProtocolFact(
                id: "capabilities",
                label: "Capability IEs",
                value: features.isEmpty ? "None decoded" : features.joined(separator: ", "),
                status: features.isEmpty ? .unknown : .good
            ),
            ProtocolFact(
                id: "vendor-ies",
                label: "Vendor elements",
                value: vendorIEs.isEmpty ? "None" : "\(vendorIEs.count) decoded",
                detail: vendorIEs.prefix(2).map(\.name).joined(separator: ", "),
                status: .info
            ),
        ]

        return ProtocolBlock(
            id: "vendor",
            title: "Vendor & capabilities",
            subtitle: "OUI, HT/VHT/HE and vendor information elements",
            systemImage: "cpu",
            facts: facts,
            status: .info
        )
    }

    // MARK: - Helpers

    private static func pmfLabel(_ required: Bool?) -> String {
        switch required {
        case true?: return "Required"
        case false?: return "Not required"
        case nil: return "Not advertised"
        }
    }

    private static func generationDetail(_ generation: WiFiStandard) -> String {
        switch generation {
        case .mode11be: return "Wi-Fi 7 — EHT, 6 GHz, MLO capable"
        case .mode11ax: return "Wi-Fi 6/6E — HE, OFDMA, 6 GHz"
        case .mode11ac: return "Wi-Fi 5 — VHT, 5 GHz"
        case .mode11n: return "Wi-Fi 4 — HT, 2.4/5 GHz"
        case .mode11a: return "Legacy 5 GHz OFDM"
        case .mode11b: return "Legacy 2.4 GHz DSSS"
        case .mode11g: return "Legacy 2.4 GHz OFDM"
        case .unknown: return "PHY mode not advertised"
        }
    }

    private static func detectedFeatures(_ network: NetworkModel) -> [String] {
        var features: [String] = []
        if network.isDFSChannel { features.append("DFS") }
        if network.wideChannelLabel == "Yes" { features.append(String(localized: "wide channel")) }
        if network.streams != nil { features.append("MIMO") }
        if network.informationElements.contains(where: { $0.name.contains("HE Capabilities") }) {
            features.append("HE")
        }
        if network.informationElements.contains(where: { $0.name.contains("VHT Capabilities") }) {
            features.append("VHT")
        }
        return features
    }

    /// Microseconds as a short human string: 1.0 s, 256 ms, 512 µs.
    private static func wakeIntervalText(_ microseconds: Int) -> String {
        if microseconds >= 1_000_000 {
            return String(format: "%.1f s", Double(microseconds) / 1_000_000)
        }
        if microseconds >= 1_000 {
            return "\(microseconds / 1_000) ms"
        }
        return "\(microseconds) µs"
    }

    private static func hasElement(_ network: NetworkModel, nameContains text: String) -> Bool {
        network.informationElements.contains { $0.name.localizedCaseInsensitiveContains(text) }
    }

    private static func hasSummary(_ network: NetworkModel, contains text: String) -> Bool {
        network.informationElements.contains { $0.summary.localizedCaseInsensitiveContains(text) }
    }
}

extension ChannelWidthAudit.Defect {
    /// One plain sentence per contradiction. Only a real conflict between two
    /// operation elements reaches this list.
    var text: String {
        switch self {
        case .htWidthWithoutSecondary:
            return "HT width bit says 40 MHz, but the secondary channel offset defines no secondary channel"
        case .secondaryWithoutHTWidth:
            return "Secondary channel offset defines a secondary channel, but the HT width bit says 20 MHz only"
        case .vhtWithoutHT:
            return "VHT Operation is present without an HT Operation element, so the 20 or 40 MHz base is unknown"
        case .vhtWiderThanHT:
            return "VHT Operation says 80 MHz or wider, but the HT width bit says 20 MHz only"
        case .vhtReservedWidth:
            return "VHT Operation uses a reserved channel width value"
        case .ehtReservedWidth:
            return "EHT Operation uses a reserved channel width value"
        case .eht320Outside6GHz:
            return "EHT Operation says 320 MHz on a 2.4 or 5 GHz channel; 320 MHz exists in 6 GHz only"
        case .eht320WithoutSecondSegment:
            return "EHT Operation says 320 MHz, but channel center segment 1 is zero"
        case .htOrVHTOnSixGHz:
            return "A 6 GHz beacon carries HT or VHT operation elements; 6 GHz uses HE and EHT only"
        case .sixGHzInfoOnLegacyBand:
            return "A 2.4 or 5 GHz beacon carries 6 GHz Operation Information"
        case .sixGHzInfoMissing:
            return "A 6 GHz beacon carries no 6 GHz Operation Information"
        }
    }
}
