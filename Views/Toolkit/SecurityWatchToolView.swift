import AppKit
import SwiftUI

/// Security Watch (P1.1): one screen for evil-twin and downgrade heuristics on
/// live beacons, plus deauth bursts observed by packet capture. Read-only.
struct SecurityWatchToolView: View {
    @ObservedObject var analyzer: AnalyzerViewModel
    @ObservedObject var monitor: MonitorViewModel
    @StateObject private var gatewayGuard = GatewayGuard.shared
    @StateObject private var vpnGuard = VPNGuard.shared
    @StateObject private var baseline = NetworkBaselineService.shared
    @StateObject private var tlsAudit = TLSInterceptionAuditModel()
    @StateObject private var firewallAudit = FirewallExposureAuditModel()
    @StateObject private var vpnRouting = VPNRoutingAuditModel()
    @StateObject private var sharesAudit = NetworkSharesAuditModel()
    @StateObject private var clockSync = ClockSyncAuditModel()
    @StateObject private var resolutionAudit = ResolutionOverridesAuditModel()
    @StateObject private var extensionsAudit = SystemExtensionsAuditModel()
    @StateObject private var profilesAudit = ConfigurationProfilesAuditModel()
    @StateObject private var sharingAudit = SharingExposureAuditModel()
    @StateObject private var privateWiFiAudit = PrivateWiFiAddressAuditModel()
    @StateObject private var linkMediaAudit = LinkMediaAuditModel()
    @StateObject private var encryptedDNSAudit = EncryptedDNSAuditModel()
    @StateObject private var resolverAudit = ResolverHealthAuditModel()
    @State private var confirmResetBaseline = false
    @State private var auditBatchID = 0
    @State private var auditBatchStartedAt: Date?
    @State private var auditBatchTask: Task<Void, Never>?

    private var isAnyAuditRunning: Bool {
        gatewayGuard.isSampling || vpnGuard.isSampling || tlsAudit.isRunning
            || firewallAudit.isRunning || vpnRouting.isRunning || sharesAudit.isRunning
            || clockSync.isRunning || resolutionAudit.isRunning || extensionsAudit.isRunning
            || profilesAudit.isRunning || sharingAudit.isRunning || privateWiFiAudit.isRunning
            || linkMediaAudit.isRunning || encryptedDNSAudit.isRunning
            || resolverAudit.isRunning
    }

    private func runAllAudits() {
        auditBatchTask?.cancel()
        auditBatchID += 1
        let current = auditBatchID
        auditBatchStartedAt = Date()
        auditBatchTask = Task {
            async let gateway: Void = gatewayGuard.sampleNow()
            async let vpn: Void = vpnGuard.sampleNow()
            async let tls: Void = tlsAudit.run()
            async let firewall: Void = firewallAudit.run()
            async let routing: Void = vpnRouting.run()
            async let shares: Void = sharesAudit.run()
            async let clock: Void = clockSync.run()
            async let resolution: Void = resolutionAudit.run()
            async let extensions: Void = extensionsAudit.run()
            async let profiles: Void = profilesAudit.run()
            async let sharing: Void = sharingAudit.run()
            async let wifi: Void = privateWiFiAudit.run()
            async let link: Void = linkMediaAudit.run()
            async let encryptedDNS: Void = encryptedDNSAudit.run()
            async let resolver: Void = resolverAudit.run()
            _ = await (
                gateway, vpn, tls, firewall, routing, shares, clock, resolution, extensions,
                profiles, sharing, wifi, link, encryptedDNS, resolver
            )
            guard !Task.isCancelled, current == auditBatchID else { return }
        }
    }

    private var report: SecurityWatchReport {
        SecurityWatchEvaluator.evaluate(networks: analyzer.allNetworks, events: monitor.events)
    }

    private var consistencyReport: SSIDConsistencyReport {
        SSIDConsistencyAuditAnalyzer.report(networks: analyzer.allNetworks)
    }

    private var wpsReport: WPSAuditReport {
        WPSAuditAnalyzer.report(networks: analyzer.allNetworks)
    }

    private var deauthEvents: [MonitorEvent] {
        let cutoff = Date().addingTimeInterval(-SecurityWatchEvaluator.deauthWindow)
        return monitor.events
            .filter { $0.kind == .deauthBurst && $0.at >= cutoff }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                summary
                sectionTitle("Network checks")
                integrityCard
                vpnCard
                vpnRoutingCard
                linkMediaCard
                clockCard
                resolutionCard
                encryptedDNSCard
                resolverCard
                sharesCard
                sectionTitle("System exposure")
                firewallCard
                sharingCard
                extensionsCard
                profilesCard
                tlsInterceptionCard
                sectionTitle("Privacy")
                privateWiFiCard
                sectionTitle("Wi-Fi beacons")
                baselineCard
                if report.networkCount == 0 {
                    noScanState
                } else if report.alerts.isEmpty {
                    cleanState
                } else {
                    alertList
                }
                deauthCard
                consistencyCard
                wpsAuditCard
                methodology
            }
            .appContentPadding()
            .confirmationDialog(
                "Reset the baseline?",
                isPresented: $confirmResetBaseline,
                titleVisibility: .visible
            ) {
                Button("Reset baseline", role: .destructive) { baseline.reset() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The next scan of this site becomes the new baseline.")
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        SectionLabel(title)
            .padding(.top, DesignToken.Spacing.small)
    }

    private var summary: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Watch summary")
                    Spacer()
                    AppButton(
                        "Check all", isBusy: isAnyAuditRunning, isEnabled: !isAnyAuditRunning
                    ) {
                        runAllAudits()
                    }
                    StatusPill(
                        text: report.networkCount == 0
                            ? "No scan yet"
                            : report.alerts.isEmpty ? "No alerts" : "\(report.alerts.count) alerts",
                        tone: report.networkCount == 0
                            ? .neutral : report.alerts.isEmpty ? .good : .bad)
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(
                        title: "Networks", value: "\(report.networkCount)", tint: .primary)
                    ToolkitMetric(
                        title: "SSIDs", value: "\(report.ssidCount)", tint: .primary)
                    ToolkitMetric(
                        title: "Critical", value: "\(report.criticalCount)",
                        tint: report.criticalCount > 0 ? AppPalette.danger : .secondary)
                    ToolkitMetric(
                        title: "Warnings", value: "\(report.warningCount)",
                        tint: report.warningCount > 0 ? AppPalette.warning : .secondary)
                    ToolkitMetric(
                        title: "SSIDs with alerts", value: "\(report.monitoredSSIDCount)",
                        tint: .primary)
                    Spacer()
                }
                Text(
                    "Heuristics over the current beacon scan: SSID groups that mix security levels, and BSSIDs with randomized addresses next to registered ones."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    /// G6: what appeared since the environment baseline was seeded.
    private var baselineCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("New since baseline")
                    Spacer()
                    Text(baseline.isSeeded ? "Watching" : "Waiting for the first scan")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(
                        title: "Known APs", value: "\(baseline.knownCount)", tint: .primary)
                    ToolkitMetric(
                        title: "New", value: "\(baseline.pending.count)",
                        tint: baseline.pending.isEmpty ? .secondary : AppPalette.warning)
                    Spacer()
                }
                if baseline.pending.isEmpty {
                    Text(
                        "No access point outside the baseline. The first scan of a place becomes the baseline; reset it when you move to a different site."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(baseline.pending.prefix(6)) { entry in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: "plus.circle")
                                .foregroundColor(AppPalette.warning)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(
                                    "\(entry.ssid) · ch \(entry.channel) · \(entry.signal) dBm"
                                )
                                .font(.caption2)
                                Text(entry.bssid)
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if let network = analyzer.allNetworks.first(where: {
                                $0.bssid.caseInsensitiveCompare(entry.bssid) == .orderedSame
                            }) {
                                AppButton("Show") {
                                    analyzer.selectedNetworkId = network.id
                                }
                            }
                        }
                    }
                    if baseline.pending.count > 6 {
                        Text("and \(baseline.pending.count - 6) more")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    HStack(spacing: DesignToken.Spacing.small) {
                        AppButton("Accept all as known") { baseline.acceptPending() }
                        AppButton("Reset baseline") { confirmResetBaseline = true }
                    }
                }
            }
        }
    }

    /// P3.7: the below-Wi-Fi checks — gateway ARP and resolver answers.
    private var integrityCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Gateway and DNS integrity")
                    if gatewayGuard.isSampling { ProgressView().controlSize(.mini) }
                    Spacer()
                    if let at = gatewayGuard.lastCheckedAt {
                        Text("Last checked \(at.formatted(date: .omitted, time: .standard))")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    AppButton(
                        "Check now", isBusy: gatewayGuard.isSampling,
                        isEnabled: !gatewayGuard.isSampling
                    ) {
                        Task { await gatewayGuard.sampleNow() }
                    }
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(
                        title: "Gateway", value: gatewayGuard.gatewayIP ?? "—", tint: .primary)
                    ToolkitMetric(
                        title: "MAC", value: gatewayGuard.gatewayMAC ?? "—",
                        tint: gatewayGuard.macChangeCount > 0 ? AppPalette.danger : .primary)
                    ToolkitMetric(
                        title: "DNS", value: resolverLabel, tint: resolverTint)
                    Spacer()
                }
                Text(gatewayGuard.resolverCheck.detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Split-routing and split-DNS view built from scutil, ifconfig and
    /// routes. Configuration only; no traffic or queries are observed.
    private var vpnRoutingCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("VPN routing and split DNS")
                    if vpnRouting.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: vpnRouting.isRunning,
                        isEnabled: !vpnRouting.isRunning
                    ) {
                        Task { await vpnRouting.run() }
                    }
                }
                Text(
                    "Reads scutil, ifconfig, route and netstat. It reports configured routes and resolvers, not observed packets, and does not call any VPN provider."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = vpnRouting.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "VPN connected",
                            value: "\(report.connectedServices.count)",
                            tint: report.connectedServices.isEmpty ? .secondary : AppPalette.ok)
                        ToolkitMetric(
                            title: "Tunnel interfaces", value: "\(report.tunnels.count)",
                            tint: report.tunnels.isEmpty ? .secondary : .primary)
                        ToolkitMetric(
                            title: "Split resolvers",
                            value: "\(report.resolvers.filter { $0.domain != nil }.count)",
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: vpnRoutingIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(vpnRoutingColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !vpnRouting.isRunning {
                    Text(
                        "No routing audit has run yet. It reads local network configuration only."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    /// Mounted network shares, SMB session signing and encryption, and NFS
    /// mount options. Read-only; no file is opened and no server is contacted.
    private var sharesCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Network shares")
                    if sharesAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: sharesAudit.isRunning,
                        isEnabled: !sharesAudit.isRunning
                    ) {
                        Task { await sharesAudit.run() }
                    }
                }
                Text(
                    "Reads mounted network shares, SMB session signing and encryption, and NFS mount options. No files are opened and nothing is sent."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = sharesAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Shares", value: "\(report.networkMounts.count)",
                            tint: report.networkMounts.isEmpty ? .secondary : .primary)
                        ToolkitMetric(
                            title: "SMB sessions", value: "\(report.smbSessions.count)",
                            tint: report.smbReadable ? .primary : .secondary)
                        ToolkitMetric(
                            title: "NFS mounts", value: "\(report.nfsSessions.count)",
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: sharesIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(sharesColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !sharesAudit.isRunning {
                    Text(
                        "No share audit has run yet. It reads mounted shares and session metadata only."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func sharesIcon(_ kind: NetworkSharesFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .smbUnavailable: return "questionmark.circle"
        case .smbLegacyDialect, .smbSigningOff, .smbEncryptionOff: return "exclamationmark.triangle"
        case .smbSigningNotDetermined: return "questionmark.circle"
        case .nfsSystemAuth, .nfsLegacyVersion: return "info.circle"
        case .noShares: return "checkmark.circle"
        }
    }

    private func sharesColor(_ kind: NetworkSharesFinding.Kind) -> Color {
        switch kind {
        case .smbLegacyDialect, .smbSigningOff, .smbEncryptionOff: return AppPalette.warning
        case .nfsSystemAuth, .nfsLegacyVersion: return .secondary
        case .noShares: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Clock offset against time.apple.com. Reports only; does not set the clock.
    private var clockCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Clock sync")
                    if clockSync.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    if let report = clockSync.report {
                        StatusPill(
                            text: report.verdict.label,
                            tone: clockTone(report.verdict))
                    }
                    AppButton(
                        "Check now", isBusy: clockSync.isRunning,
                        isEnabled: !clockSync.isRunning
                    ) {
                        Task { await clockSync.run() }
                    }
                }
                Text(
                    "Queries time.apple.com with sntp and reports the clock offset. It does not change the clock and needs no admin rights."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = clockSync.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Offset",
                            value: report.offsetText ?? String(localized: "Not measured"),
                            tint: clockTone(report.verdict).color)
                        ToolkitMetric(
                            title: "Error bound",
                            value: report.errorText ?? "—",
                            tint: .secondary)
                        ToolkitMetric(
                            title: "Server", value: report.serverText,
                            tint: .primary)
                        Spacer()
                    }
                    Text(verbatim: report.detail)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !clockSync.isRunning {
                    Text("No clock check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func clockTone(_ verdict: ClockSyncVerdict) -> StatusTone {
        switch verdict {
        case .aligned: return .good
        case .off: return .warning
        case .farOff: return .bad
        case .notMeasured: return .neutral
        }
    }

    /// `/etc/hosts`, `/etc/resolver` and search domains. File overrides only;
    /// no DNS query is sent and no cache is changed.
    private var resolutionCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Resolution overrides")
                    if resolutionAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: resolutionAudit.isRunning,
                        isEnabled: !resolutionAudit.isRunning
                    ) {
                        Task { await resolutionAudit.run() }
                    }
                }
                Text(
                    "Reads /etc/hosts, /etc/resolver and the search domains from scutil --dns. It does not query DNS or change the cache."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = resolutionAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Hosts entries",
                            value: report.hostsReadable
                                ? "\(report.hostsEntries.count)"
                                : String(localized: "Not measured"),
                            tint: report.hostsReadable ? .primary : .secondary)
                        ToolkitMetric(
                            title: "Resolver files",
                            value: report.resolverFiles.map { "\($0.count)" }
                                ?? String(localized: "Not measured"),
                            tint: .primary)
                        ToolkitMetric(
                            title: "Search domains", value: "\(report.searchDomains.count)",
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: resolutionIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(resolutionColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !resolutionAudit.isRunning {
                    Text("No resolution override check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func resolutionIcon(_ kind: ResolutionOverridesFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .hostsUnreadable, .resolverUnreadable: return "questionmark.circle"
        case .hostsAppleNames, .searchDomainLocal: return "exclamationmark.triangle"
        case .hostsCustom, .hostsLocalNames, .resolverFile: return "info.circle"
        case .noOverrides: return "checkmark.circle"
        }
    }

    private func resolutionColor(_ kind: ResolutionOverridesFinding.Kind) -> Color {
        switch kind {
        case .hostsAppleNames, .searchDomainLocal: return AppPalette.warning
        case .hostsCustom, .hostsLocalNames, .resolverFile: return .secondary
        case .noOverrides: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Installed system extensions: what can see or modify traffic by design.
    private var extensionsCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("System extensions")
                    if extensionsAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: extensionsAudit.isRunning,
                        isEnabled: !extensionsAudit.isRunning
                    ) {
                        Task { await extensionsAudit.run() }
                    }
                }
                Text(
                    "Lists installed system extensions with team ID and activation state from systemextensionsctl. It does not show which traffic is filtered."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = extensionsAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Extensions",
                            value: report.readable
                                ? "\(report.extensions.count)"
                                : String(localized: "Not measured"),
                            tint: report.readable ? .primary : .secondary)
                        ToolkitMetric(
                            title: "Network",
                            value: report.readable
                                ? "\(report.networkCount)" : String(localized: "Not measured"),
                            tint: .primary)
                        ToolkitMetric(
                            title: "Endpoint",
                            value: report.readable
                                ? "\(report.endpointCount)" : String(localized: "Not measured"),
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: extensionsIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(extensionsColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !extensionsAudit.isRunning {
                    Text("No system extension check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func extensionsIcon(_ kind: SystemExtensionsFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .unreadable: return "questionmark.circle"
        case .networkExtensions, .endpointExtensions: return "info.circle"
        case .disabledExtensions: return "pause.circle"
        case .noneThirdParty: return "checkmark.circle"
        }
    }

    private func extensionsColor(_ kind: SystemExtensionsFinding.Kind) -> Color {
        switch kind {
        case .networkExtensions, .endpointExtensions: return .secondary
        case .disabledExtensions: return AppPalette.warning
        case .noneThirdParty: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Installed configuration profiles and the payload types they claim.
    private var profilesCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Configuration profiles")
                    if profilesAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: profilesAudit.isRunning,
                        isEnabled: !profilesAudit.isRunning
                    ) {
                        Task { await profilesAudit.run() }
                    }
                }
                Text(
                    "Reads system_profiler SPConfigurationProfileDataType and lists installed profiles with their payload types. It does not validate a profile's signature."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = profilesAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Profiles",
                            value: report.readable
                                ? "\(report.profiles.count)" : String(localized: "Not measured"),
                            tint: report.readable ? .primary : .secondary)
                        ToolkitMetric(
                            title: "Network or security",
                            value: report.readable
                                ? "\(report.networkProfileCount)" : String(localized: "Not measured"),
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: profilesIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(profilesColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !profilesAudit.isRunning {
                    Text("No configuration profiles check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func profilesIcon(_ kind: ConfigurationProfilesFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .unreadable: return "questionmark.circle"
        case .noProfiles: return "checkmark.circle"
        case .networkProfile, .removalDisallowed: return "info.circle"
        }
    }

    private func profilesColor(_ kind: ConfigurationProfilesFinding.Kind) -> Color {
        switch kind {
        case .noProfiles: return AppPalette.ok
        case .networkProfile, .removalDisallowed: return .secondary
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// AirDrop, Screen Sharing, File Sharing and Internet Sharing state.
    private var sharingCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Sharing exposure")
                    if sharingAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: sharingAudit.isRunning,
                        isEnabled: !sharingAudit.isRunning
                    ) {
                        Task { await sharingAudit.run() }
                    }
                }
                Text(
                    "Reads AirDrop discoverability, the Screen Sharing and File Sharing launchd jobs, the NAT file and IP forwarding. It does not scan the network."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = sharingAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "AirDrop", value: report.airDrop.label,
                            tint: report.airDrop == .everyone ? AppPalette.warning : .primary)
                        ToolkitMetric(
                            title: "Screen Sharing", value: report.screenSharing.label,
                            tint: report.screenSharing == .loaded
                                ? AppPalette.warning : .secondary)
                        ToolkitMetric(
                            title: "File Sharing", value: report.fileSharing.label,
                            tint: report.fileSharing == .loaded
                                ? AppPalette.warning : .secondary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: sharingIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(sharingColor(report, finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !sharingAudit.isRunning {
                    Text("No sharing exposure check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func sharingIcon(_ kind: SharingExposureFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .internetSharingActive: return "exclamationmark.triangle"
        case .screenSharing, .fileSharing: return "person.2"
        case .airDrop: return "dot.radiowaves.left.and.right"
        case .forwardingOn: return "info.circle"
        case .noExposure: return "checkmark.circle"
        }
    }

    private func sharingColor(_ report: SharingExposureReport, _ kind: SharingExposureFinding.Kind)
        -> Color
    {
        switch kind {
        case .internetSharingActive: return AppPalette.warning
        case .screenSharing:
            return report.screenSharing == .loaded ? AppPalette.warning : AppPalette.ok
        case .fileSharing:
            return report.fileSharing == .loaded ? AppPalette.warning : AppPalette.ok
        case .airDrop:
            return report.airDrop == .everyone ? AppPalette.warning : AppPalette.ok
        case .forwardingOn: return .secondary
        case .noExposure: return AppPalette.ok
        case .summary: return .accentColor
        }
    }

    /// Wi-Fi address in use compared with the hardware address.
    private var privateWiFiCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Private Wi-Fi address")
                    if privateWiFiAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    if let report = privateWiFiAudit.report {
                        StatusPill(
                            text: report.verdict.label,
                            tone: privateWiFiTone(report.verdict))
                    }
                    AppButton(
                        "Check now", isBusy: privateWiFiAudit.isRunning,
                        isEnabled: !privateWiFiAudit.isRunning
                    ) {
                        Task { await privateWiFiAudit.run() }
                    }
                }
                Text(
                    "Compares the Wi-Fi address in use with the hardware address. macOS does not expose the Off, Fixed or Rotating setting to a standard app."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = privateWiFiAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "In use",
                            value: report.inUseMAC ?? String(localized: "not determined"),
                            tint: privateWiFiTone(report.verdict).color)
                        ToolkitMetric(
                            title: "Hardware",
                            value: report.hardwareMAC ?? String(localized: "not determined"),
                            tint: .secondary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: privateWiFiIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(privateWiFiFindingColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !privateWiFiAudit.isRunning {
                    Text("No private Wi-Fi address check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func privateWiFiTone(_ verdict: PrivateWiFiVerdict) -> StatusTone {
        switch verdict {
        case .privateAddress: return .good
        case .hardwareAddress: return .info
        case .unexpectedAddress: return .warning
        default: return .neutral
        }
    }

    private func privateWiFiIcon(_ kind: PrivateWiFiFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .privateAddress: return "checkmark.shield"
        case .hardwareAddress, .unexpectedAddress: return "info.circle"
        case .noWiFi, .noAddress, .masked, .hardwareLocallyAdministered:
            return "questionmark.circle"
        }
    }

    private func privateWiFiFindingColor(_ kind: PrivateWiFiFinding.Kind) -> Color {
        switch kind {
        case .privateAddress: return AppPalette.ok
        case .unexpectedAddress: return AppPalette.warning
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Link state, negotiated media, MTU and tunnel MTU compared with parent.
    private var linkMediaCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Link media and MTU")
                    if linkMediaAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: linkMediaAudit.isRunning,
                        isEnabled: !linkMediaAudit.isRunning
                    ) {
                        Task { await linkMediaAudit.run() }
                    }
                }
                Text(
                    "Reads ifconfig, networksetup media and MTU settings and the default route. Speed and duplex are not reported for Wi-Fi."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = linkMediaAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Active ports", value: "\(report.activePortCount)",
                            tint: report.activePortCount > 0 ? AppPalette.ok : .secondary)
                        ToolkitMetric(
                            title: "Default interface",
                            value: report.defaultInterface ?? String(localized: "not determined"),
                            tint: .primary)
                        ToolkitMetric(
                            title: "Tunnels", value: "\(report.tunnelMTUs.count)", tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: linkMediaIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(linkMediaColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !linkMediaAudit.isRunning {
                    Text("No link media check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func linkMediaIcon(_ kind: LinkMediaFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .wifiLink: return "wifi"
        case .slowLink, .halfDuplex, .forcedMediaMismatch, .tunnelMTU:
            return "exclamationmark.triangle"
        case .mtuDrift, .noActivePort, .noWiFi: return "info.circle"
        }
    }

    private func linkMediaColor(_ kind: LinkMediaFinding.Kind) -> Color {
        switch kind {
        case .slowLink, .halfDuplex, .forcedMediaMismatch, .tunnelMTU:
            return AppPalette.warning
        case .wifiLink: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Encrypted DNS intent from DHCP option 162, DDR and scutil --dns.
    private var encryptedDNSCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Encrypted DNS")
                    if encryptedDNSAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: encryptedDNSAudit.isRunning,
                        isEnabled: !encryptedDNSAudit.isRunning
                    ) {
                        Task { await encryptedDNSAudit.run() }
                    }
                }
                Text(
                    "Reads the DHCP lease (option 162), queries the local resolver for _dns.resolver.arpa and checks scutil --dns for a loopback nameserver."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = encryptedDNSAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "DHCP option 162", value: encryptedDNSOptionLabel(report),
                            tint: report.dnrAdvertised == true ? AppPalette.ok : .secondary)
                        ToolkitMetric(
                            title: "DDR probe", value: report.ddr.label,
                            tint: report.ddr == .advertised ? AppPalette.ok : .secondary)
                        ToolkitMetric(
                            title: "DNS server",
                            value: report.dnsServer ?? String(localized: "not determined"),
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: encryptedDNSIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(encryptedDNSColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !encryptedDNSAudit.isRunning {
                    Text("No encrypted DNS check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func encryptedDNSOptionLabel(_ report: EncryptedDNSReport) -> String {
        guard let advertised = report.dnrAdvertised else {
            return String(localized: "not determined")
        }
        return advertised ? String(localized: "advertised") : String(localized: "not advertised")
    }

    private func encryptedDNSIcon(_ kind: EncryptedDNSFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .unreadable, .ddrRefused, .ddrNotMeasurable, .noDNSServer:
            return "questionmark.circle"
        default: return "info.circle"
        }
    }

    private func encryptedDNSColor(_ kind: EncryptedDNSFinding.Kind) -> Color {
        switch kind {
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Resolver order, reachability and duplicate servers from scutil --dns.
    private var resolverCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Resolver health")
                    if resolverAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: resolverAudit.isRunning,
                        isEnabled: !resolverAudit.isRunning
                    ) {
                        Task { await resolverAudit.run() }
                    }
                }
                Text(
                    "Reads scutil --dns and the default route and checks resolver order, reachability and duplicate nameservers. It does not send DNS queries."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = resolverAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Resolvers",
                            value: report.readable
                                ? "\(report.blocks.count)" : String(localized: "Not measured"),
                            tint: report.readable ? .primary : .secondary)
                        ToolkitMetric(
                            title: "Nameservers",
                            value: report.readable
                                ? "\(report.uniqueNameservers.count)"
                                : String(localized: "Not measured"),
                            tint: .primary)
                        ToolkitMetric(
                            title: "Search domains",
                            value: report.readable
                                ? "\(report.searchDomainCount)" : String(localized: "Not measured"),
                            tint: .primary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: resolverIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(resolverColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !resolverAudit.isRunning {
                    Text("No resolver health check has run yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func resolverIcon(_ kind: ResolverHealthFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .unreadable: return "questionmark.circle"
        case .noDefaultResolver, .interfaceWithoutResolver: return "exclamationmark.triangle"
        case .notReachable, .duplicateServer, .orderTie: return "info.circle"
        }
    }

    private func resolverColor(_ kind: ResolverHealthFinding.Kind) -> Color {
        switch kind {
        case .noDefaultResolver, .interfaceWithoutResolver: return AppPalette.warning
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    private func vpnRoutingIcon(_ kind: VPNRoutingFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .tunnelObserved, .fullTunnel, .vpnServiceConnected: return "lock.shield"
        case .splitRouting, .splitDNS, .scopedDNS, .attributionUnknown: return "arrow.triangle.branch"
        case .noTunnel: return "checkmark.circle"
        }
    }

    private func vpnRoutingColor(_ kind: VPNRoutingFinding.Kind) -> Color {
        switch kind {
        case .fullTunnel, .vpnServiceConnected: return AppPalette.ok
        case .splitRouting, .splitDNS, .scopedDNS, .attributionUnknown:
            return .secondary
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// Root-free view of the Application Firewall, TCP listeners and the
    /// Remote Login launchd job. pf stays explicitly undetermined.
    private var firewallCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Firewall and listeners")
                    if firewallAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: firewallAudit.isRunning,
                        isEnabled: !firewallAudit.isRunning
                    ) {
                        Task { await firewallAudit.run() }
                    }
                }
                Text(
                    "Reads the local Application Firewall settings, the TCP listener table and the Remote Login launchd job. No ports are probed and nothing is sent."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = firewallAudit.report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Firewall", value: report.state.label,
                            tint: report.state == .off ? AppPalette.warning : .primary)
                        ToolkitMetric(
                            title: "Stealth", value: boolText(report.stealth), tint: .primary)
                        ToolkitMetric(
                            title: "Listeners", value: "\(report.listeners.count)",
                            tint: report.wildcardListenerCount > 0
                                ? AppPalette.warning : .secondary)
                        Spacer()
                    }
                    Text(report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !report.listeners.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(report.listeners.prefix(10)) { listener in
                                if listener.id != report.listeners.first?.id { Divider() }
                                HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                                    Image(systemName: firewallListenerIcon(listener.scope))
                                        .font(.caption2)
                                        .foregroundColor(
                                            listener.scope == .wildcard
                                                ? AppPalette.warning : .secondary
                                        )
                                        .frame(width: DesignToken.Layout.rowIconSlot)
                                        .accessibilityHidden(true)
                                    Text(verbatim: firewallListenerText(listener))
                                        .font(.caption.monospaced())
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, DesignToken.Spacing.tight)
                            }
                        }
                        .padding(.horizontal, DesignToken.Spacing.compact)
                        .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
                    }
                    ForEach(report.findings.prefix(10)) { finding in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: firewallFindingIcon(finding.kind))
                                .font(.caption2)
                                .foregroundColor(firewallFindingColor(finding.kind))
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                .accessibilityHidden(true)
                            Text(verbatim: finding.text)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(Text(verbatim: finding.text))
                    }
                } else if !firewallAudit.isRunning {
                    Text(
                        "No firewall check has run yet. It reads local firewall settings and the TCP listener table only."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func boolText(_ value: Bool?) -> String {
        guard let value else { return String(localized: "not determined") }
        return value ? String(localized: "on") : String(localized: "off")
    }

    private func firewallListenerText(_ listener: TCPListener) -> String {
        let owner = listener.pid.map { "pid \($0)" } ?? String(localized: "pid unknown")
        return "\(listener.proto) \(listener.address) · \(listener.port) · \(owner)"
    }

    private func firewallListenerIcon(_ scope: TCPListener.Scope) -> String {
        switch scope {
        case .wildcard: return "network"
        case .loopback: return "desktopcomputer"
        case .linkLocal: return "link"
        case .interfaceAddress: return "cable.connector"
        }
    }

    private func firewallFindingIcon(_ kind: FirewallExposureFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .firewallOff, .wildcardListeners: return "exclamationmark.triangle"
        case .stealthOff, .remoteLoginLoaded: return "info.circle"
        case .firewallBlockAll, .firewallLimited: return "checkmark.shield"
        case .firewallUndetermined, .pfUndetermined: return "questionmark.circle"
        case .remoteLoginAbsent: return "checkmark.circle"
        }
    }

    private func firewallFindingColor(_ kind: FirewallExposureFinding.Kind) -> Color {
        switch kind {
        case .firewallOff, .wildcardListeners: return AppPalette.warning
        case .firewallBlockAll, .firewallLimited, .remoteLoginAbsent: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    /// HTTPS interception seen from LanFi itself: a chain that the system
    /// trusts but that fails against the immutable system roots alone means a
    /// locally trusted CA is in the path. Other apps are out of scope.
    private var tlsInterceptionCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("TLS interception")
                    if tlsAudit.isRunning { ProgressView().controlSize(.mini) }
                    Spacer()
                    if let report = tlsAudit.report {
                        StatusPill(
                            text: report.verdict.title,
                            tone: report.verdict == .intercepted
                                ? .warning : (report.verdict == .notDetected ? .good : .neutral))
                    }
                    AppButton(
                        "Check now", isBusy: tlsAudit.isRunning, isEnabled: !tlsAudit.isRunning
                    ) {
                        Task { await tlsAudit.run() }
                    }
                }
                Text(
                    "Checks three public hosts from this Mac. A locally trusted CA in the path is real, but it can be a company, a debugging proxy or an attacker; this does not show that other apps are inspected."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let report = tlsAudit.report {
                    Text(report.summary)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(report.probes) { probe in
                            if probe.id != report.probes.first?.id { Divider() }
                            HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                                Image(systemName: icon(for: probe))
                                    .foregroundColor(tint(for: probe))
                                    .frame(width: DesignToken.Layout.rowIconSlot)
                                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                    Text(probe.host)
                                        .font(.caption.monospaced())
                                    if let root = probe.rootSubject {
                                        Text(String(format: String(localized: "Root CA: %@"), root))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                                Text(probe.statusText)
                                    .font(.caption2)
                                    .foregroundColor(tint(for: probe))
                            }
                            .padding(.vertical, DesignToken.Spacing.tight)
                        }
                    }
                    .padding(.horizontal, DesignToken.Spacing.compact)
                    .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
                    if let proxyNote = report.proxyNote {
                        Text(proxyNote)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        AppButton("Copy", tone: .secondary) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(report.exportText, forType: .string)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    private func icon(for probe: TLSInterceptionProbe) -> String {
        if probe.wasIntercepted { return "exclamationmark.shield.fill" }
        if probe.error != nil { return "questionmark.circle" }
        return probe.isPublicTrust ? "checkmark.shield.fill" : "xmark.shield.fill"
    }

    private func tint(for probe: TLSInterceptionProbe) -> Color {
        if probe.wasIntercepted { return AppPalette.warning }
        if probe.error != nil { return .secondary }
        return probe.isPublicTrust ? AppPalette.ok : AppPalette.warning
    }

    /// P3.4: tunnel state and the two leak indicators.
    private var vpnCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("VPN and leaks")
                    if vpnGuard.isSampling { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton(
                        "Check now", isBusy: vpnGuard.isSampling,
                        isEnabled: !vpnGuard.isSampling
                    ) {
                        Task { await vpnGuard.sampleNow() }
                    }
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(
                        title: "Tunnel",
                        value: vpnGuard.report.vpn.isUp
                            ? vpnGuard.report.vpn.interfaceLabel ?? "Up" : "None",
                        tint: vpnGuard.report.vpn.isUp ? AppPalette.ok : .secondary)
                    ToolkitMetric(
                        title: "DNS", value: leakLabel(vpnGuard.report.dns.status),
                        tint: leakTint(vpnGuard.report.dns.status))
                    ToolkitMetric(
                        title: "IPv6", value: leakLabel(vpnGuard.report.ipv6.status),
                        tint: leakTint(vpnGuard.report.ipv6.status))
                    Spacer()
                }
                Text(vpnGuard.report.vpn.detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if vpnGuard.report.dns.status == .leak {
                    Text(vpnGuard.report.dns.detail)
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if vpnGuard.report.ipv6.status == .leak {
                    Text(vpnGuard.report.ipv6.detail)
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func leakLabel(_ status: LeakStatus) -> String {
        switch status {
        case .ok: return String(localized: "No leak")
        case .leak: return String(localized: "Possible leak")
        case .unknown: return String(localized: "Not checked yet")
        }
    }

    private func leakTint(_ status: LeakStatus) -> Color {
        switch status {
        case .ok: return AppPalette.ok
        case .leak: return AppPalette.warning
        case .unknown: return .secondary
        }
    }

    private var resolverLabel: String {
        switch gatewayGuard.resolverCheck.verdict {
        case .match: return String(localized: "Match")
        case .mismatch: return String(localized: "Mismatch")
        case .unknown: return String(localized: "Not checked yet")
        }
    }

    private var resolverTint: Color {
        switch gatewayGuard.resolverCheck.verdict {
        case .match: return AppPalette.ok
        case .mismatch: return AppPalette.warning
        case .unknown: return .secondary
        }
    }

    private var noScanState: some View {
        ToolkitEmptyState(
            icon: "wifi.slash",
            title: "No scan yet",
            message:
                "Run a Wi-Fi scan so Security Watch can compare the security levels of the SSIDs in range."
        )
    }

    private var cleanState: some View {
        ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                Image(systemName: "checkmark.shield.fill")
                    .font(Theme.Typography.leadingGlyphLarge)
                    .foregroundColor(AppPalette.ok)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    Text("No twin or downgrade signatures in this scan").font(.callout.bold())
                    Text(
                        "Every SSID currently in range advertises one consistent security level, and no BSSID pair looks like a weaker copy. This checks beacons only — it cannot see a twin that is not beaconing yet."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
    }

    private var alertList: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            ForEach(report.alerts) { alert in
                alertRow(alert)
            }
        }
    }

    private func alertRow(_ alert: SecurityWatchAlert) -> some View {
        ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                Image(systemName: alert.kind.icon)
                    .font(Theme.Typography.leadingGlyph)
                    .foregroundColor(alert.severity.color)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text(alert.kind.title).font(.callout.bold())
                        AppBadge(
                            text: alert.severity.label,
                            color: alert.severity.color,
                            style: .pill)
                    }
                    Text("\(alert.ssid) · \(alert.bssid)")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                    Text(alert.detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if let network = analyzer.allNetworks.first(where: {
                    $0.bssid.caseInsensitiveCompare(alert.bssid) == .orderedSame
                }) {
                    AppButton("Show") {
                        analyzer.selectedNetworkId = network.id
                    }
                }
            }
        }
    }

    private var deauthCard: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Live deauth")
                    Spacer()
                    Text("\(deauthEvents.count) in 15 min")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                if deauthEvents.isEmpty {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                        Text(
                            "No deauthentication burst recorded. macOS gives normal apps no passive deauth feed, so this appears only after a packet capture (Capture tab → Analyze capture)."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        AppButton("Open Capture", systemImage: "record.circle") {
                            AppRouter.shared.request(
                                .wifiPanel(WiFiPanel.capture.rawValue))
                        }
                    }
                    .padding(.horizontal, DesignToken.Spacing.card)
                    .padding(.bottom, DesignToken.Spacing.card)
                } else {
                    ForEach(Array(deauthEvents.reversed().prefix(20))) { event in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: "bolt.trianglebadge.exclamationmark")
                                .foregroundColor(AppPalette.danger)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(event.detail).font(.caption2)
                                Text(
                                    "\(event.ssid.isEmpty ? "unknown SSID" : event.ssid) · \(event.bssid) · \(event.at.formatted(date: .abbreviated, time: .standard))"
                                )
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.vertical, DesignToken.Spacing.tight)
                    }
                    .padding(.bottom, DesignToken.Spacing.compact)
                }
            }
        }
    }

    /// One-scan consistency checks with deliberately calm wording. Multi-AP
    /// and multi-band groups are normal; only differences are "to verify".
    private var consistencyCard: some View {
        let report = consistencyReport
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("SSID consistency")
                    Spacer()
                    Text(
                        "\(report.networkCount) networks · \(report.ssidCount) SSIDs"
                    )
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                }
                Text(report.caveat)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(report.findings.prefix(10)) { finding in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: consistencyIcon(finding.kind))
                            .font(.caption2)
                            .foregroundColor(consistencyColor(finding.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                            .accessibilityHidden(true)
                        Text(verbatim: finding.text)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(verbatim: finding.text))
                }
                if report.findings.count > 10 {
                    Text(
                        String(
                            format: String(localized: "and %lld more"),
                            report.findings.count - 10)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    /// WPS findings use calm wording: the element is self-reported, an absent
    /// element is not proof WPS is off, and AP Setup Locked is a mitigation.
    private var wpsAuditCard: some View {
        let report = wpsReport
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("WPS audit")
                    Spacer()
                    Text(
                        "\(report.advertisedCount) of \(report.networkCount) networks"
                    )
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                }
                Text(report.caveat)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(report.findings.prefix(12)) { finding in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: wpsIcon(finding.kind))
                            .font(.caption2)
                            .foregroundColor(wpsColor(finding.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                            .accessibilityHidden(true)
                        Text(verbatim: finding.text)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(verbatim: finding.text))
                }
                if report.findings.count > 12 {
                    Text(
                        String(
                            format: String(localized: "and %lld more"),
                            report.findings.count - 12)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func wpsIcon(_ kind: WPSAuditFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .advertised: return "wifi"
        case .stateNotConfigured, .lockNotReported: return "questionmark.circle"
        case .pinMethods: return "key"
        case .setupLocked: return "lock"
        case .registrarActive: return "person.crop.circle.badge.checkmark"
        case .malformed: return "exclamationmark.triangle"
        case .none: return "checkmark.circle"
        }
    }

    private func wpsColor(_ kind: WPSAuditFinding.Kind) -> Color {
        switch kind {
        case .pinMethods, .stateNotConfigured, .lockNotReported:
            return AppPalette.warning
        case .malformed: return AppPalette.warning
        case .none: return AppPalette.ok
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    private func consistencyIcon(_ kind: SSIDConsistencyFinding.Kind) -> String {
        switch kind {
        case .essGroup: return "rectangle.3.group"
        case .channelInconsistency: return "arrow.left.and.right"
        case .securityInconsistency, .securityVaries: return "lock.rotation"
        case .locallyAdministered: return "info.circle"
        case .malformedBSSID: return "exclamationmark.triangle"
        case .none: return "checkmark.circle"
        }
    }

    private func consistencyColor(_ kind: SSIDConsistencyFinding.Kind) -> Color {
        switch kind {
        case .channelInconsistency, .securityInconsistency, .malformedBSSID:
            return AppPalette.warning
        case .none: return AppPalette.ok
        case .essGroup, .securityVaries, .locallyAdministered: return .secondary
        }
    }

    private var methodology: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                SectionLabel("What this checks")
                Text(
                    "Evil twin: the same SSID is advertised with a lower security class (open or WEP) than another BSSID of that SSID, and the weaker radio is not an inferred co-located radio of the stronger one. Downgrade: the same pattern with WPA/WPA2. Randomized BSSID: a locally administered address next to registered hardware addresses for one SSID. Deauth: a captured burst from the Wi-Fi Monitor."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Text(
                    "Below Wi-Fi: the default gateway's MAC is re-read from the ARP table every 2 minutes, and every 10 minutes the system resolver's answer for a canary host is compared with Cloudflare's direct answer. Both are warnings, not proof: a CDN legitimately varies by resolver."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Text(
                    "VPN: the tunnel is detected from the default route and up `utun`/`ipsec`/`ppp` interfaces; a DNS leak is reported when the resolver actually in use is not one the tunnel pushed, and an IPv6 leak when a global IPv6 default route leaves through a non-tunnel interface. Both are indicators, not proof — split DNS and split-default tunnels do this legitimately."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Text(
                    "These are heuristics, not proof. LanFi never frames, injects or deauthenticates; confirm a suspected twin against your controller's AP list."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

}
