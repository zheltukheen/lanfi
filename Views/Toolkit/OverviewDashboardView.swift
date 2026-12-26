import SwiftUI
import LanFiCore

/// The default screen: what this Mac is connected to, whether it works, and
/// what LanFi is watching right now, with one route into the tool that explains
/// each number.
///
/// The Wi-Fi analyzer is one part of the app, not the whole of it. Every value
/// comes from a service the app already runs — the dashboard never starts a scan
/// loop or a second sampler of its own.
struct OverviewDashboardView: View {
    @ObservedObject var toolkit: ToolkitViewModel
    /// Defaults to the one shared meter so the screen also builds outside the
    /// main window (previews, snapshots, smoke tests) without an environment.
    @ObservedObject var meter: MenuBarMeterModel = .shared
    @EnvironmentObject private var analyzer: AnalyzerViewModel
    @EnvironmentObject private var uptime: UptimeMonitor
    @StateObject private var connectivity = ConnectivityWatchdog.shared
    @StateObject private var accounting = TrafficAccounting.shared
    @StateObject private var gateway = GatewayGuard.shared
    @StateObject private var vpn = VPNGuard.shared
    @StateObject private var automation = LinkAutomation.shared
    @StateObject private var locationAccess = LocationAccessCenter.shared
    @ObservedObject var speedTest: SpeedTestToolModel
    @EnvironmentObject private var uiState: AppUIState
    @Binding var selectedBand: WiFiBand?
    @Binding var selectedChannel: SupportedChannel?

    private var latestSpeedMatch: SpeedTestMatch? {
        guard let network = connected, analyzer.loadedSession == nil else { return nil }
        return SpeedTestHistoryIndex.latestMatch(on: network, in: speedTest.history)
    }

    private var latestSpeed: ThroughputReport? { latestSpeedMatch?.report }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                attentionCard
                heroRow
                wifiRow
                HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                    workloadCard
                    uptimeCard.dashboardLink { toolkit.select(.uptimeMonitor) }
                    linkCard.dashboardLink { SettingsRouter.shared.open(.general) }
                }
                .fixedSize(horizontal: false, vertical: true)
                actionRow
            }
            .appContentPadding()
        }
    }

    // MARK: - Plain-language summary

    /// What an ordinary user should look at first. Every item is a check the
    /// app already runs; the card only ranks them and links to the tool that
    /// explains the number, instead of leaving the reader to read five tiles.
    private enum Destination {
        case tool(ToolboxTool)
        case settings
        case location
    }

    private struct Issue: Identifiable {
        let id: String
        let title: String
        let detail: String
        let icon: String
        let tone: StatusTone
        let destination: Destination
    }

    private var issues: [Issue] {
        var found: [Issue] = []
        switch connectivity.verdict {
        case .offline:
            found.append(
                Issue(
                    id: "offline", title: String(localized: "No internet"),
                    detail: String(localized: "The router answers but nothing beyond it does."),
                    icon: "wifi.exclamationmark", tone: .bad,
                    destination: .tool(.internetCheck)))
        case .captivePortal:
            found.append(
                Issue(
                    id: "portal", title: String(localized: "Sign-in page waiting"),
                    detail: String(localized: "This network asks you to sign in before it works."),
                    icon: "hand.raised", tone: .warning, destination: .tool(.internetCheck)))
        case .online, .unknown:
            break
        }
        if vpn.report.hasLeak {
            found.append(
                Issue(
                    id: "vpn-leak", title: String(localized: "VPN leak"),
                    detail: String(localized: "Traffic escapes the tunnel while the VPN is up."),
                    icon: "exclamationmark.shield", tone: .bad,
                    destination: .tool(.securityWatch)))
        }
        if case .mismatch = gateway.resolverCheck.verdict {
            found.append(
                Issue(
                    id: "dns", title: String(localized: "DNS answers differ"),
                    detail: String(localized: "A public resolver disagrees with this network's DNS."),
                    icon: "questionmark.circle", tone: .warning,
                    destination: .tool(.internetCheck)))
        }
        if let network = connected, network.signal < -75 {
            found.append(
                Issue(
                    id: "signal", title: String(localized: "Weak Wi-Fi signal"),
                    detail: String(localized: "Move closer to the access point for a stable link."),
                    icon: "cellularbars", tone: .warning,
                    destination: .tool(.wifiAnalyzer)))
        }
        if let network = connected, isInsecure(network) {
            found.append(
                Issue(
                    id: "security", title: String(localized: "This network is not protected"),
                    detail: String(localized: "Traffic is not encrypted over the air on this network."),
                    icon: "lock.open", tone: .warning,
                    destination: .tool(.wifiAnalyzer)))
        }
        if !locationAccess.isAuthorized && !analyzer.isLocationAuthorized {
            found.append(
                Issue(
                    id: "location", title: String(localized: "Network names are hidden"),
                    detail: String(
                        localized:
                            "macOS needs Location access before LanFi can show SSIDs and channels."),
                    icon: "location.slash", tone: .warning, destination: .location))
        }
        return found
    }

    private func isInsecure(_ network: NetworkModel) -> Bool {
        let security = network.security.lowercased()
        return security.contains("open") || security.contains("none")
            || security.contains("wep")
    }

    @ViewBuilder
    private var attentionCard: some View {
        let issues = self.issues
        if !issues.isEmpty {
            ToolkitCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack {
                        SectionLabel("Worth a look")
                        Spacer()
                        Text(verbatim: "\(issues.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    ForEach(issues) { issue in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: issue.icon)
                                .foregroundColor(issue.tone.color)
                                .frame(width: DesignToken.Layout.rowIconSlot)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(issue.title)
                                    .font(.callout.weight(.medium))
                                Text(issue.detail)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: DesignToken.Spacing.small)
                            AppButton("Open", tone: .quiet) { open(issue.destination) }
                        }
                    }
                }
            }
        }
    }

    private func open(_ destination: Destination) {
        switch destination {
        case .tool(let tool): toolkit.select(tool)
        case .settings: SettingsRouter.shared.open(.general)
        case .location: locationAccess.presentPrompt()
        }
    }

    private func signalTone(_ rssi: Int) -> StatusTone {
        switch rssi {
        case (-67)...: return .good
        case (-75)..<(-67): return .warning
        default: return .bad
        }
    }

    // MARK: - Hero: link and internet

    private var connected: NetworkModel? {
        // B03: one saved live-link fact, independent of table filters and of
        // archive contents. No fallback to the visible or persistent list.
        analyzer.connectedNetwork
    }

    private var qualityScore: Int? {
        guard let connected else { return nil }
        return analyzer.metrics(for: connected)?.qualityScore
    }

    private var heroRow: some View {
        ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.section) {
                connectionCard
                Divider()
                internetCard
                Divider()
                throughputCard
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Connection")
                Spacer()
                if let network = connected {
                    StatusPill(text: bandLegendTitle(network.band), tone: .neutral)
                }
            }

            if let network = connected {
                Button {
                    inspect(network)
                } label: {
                    HStack {
                        Text(analyzer.displayName(for: network))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .help("Open Wi-Fi Analyzer")
                .font(Theme.Typography.metricLarge)

                HStack(spacing: DesignToken.Spacing.tight) {
                    signalChip(network)
                    if let qualityScore {
                        chip(
                            title: String(localized: "Quality"),
                            value: "\(qualityScore)/100",
                            tone: qualityScore >= 70 ? .good : (qualityScore >= 45 ? .warning : .bad)
                        )
                    }
                    Spacer(minLength: 0)
                }

                LevelBar(
                    fraction: levelFraction(for: network),
                    color: AppPalette.band(network.band))

                Text(
                    verbatim:
                        "\(String(localized: "Channel")) \(network.channel) · \(network.channelWidthLabel) · \(network.security)"
                )
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

                HStack(spacing: DesignToken.Spacing.card) {
                    fact(
                        title: "Link rate", value: OverviewLinkRate.text(maxRate: network.maxRate),
                        detail: nil)
                    Text(scanLine)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            } else {
                Text("No Wi-Fi connection")
                    .font(Theme.Typography.cardTitle)
                Text(
                    "Ethernet may be carrying traffic, or Location access is off so SSIDs are hidden."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                AppButton("Open Wi-Fi Analyzer", tone: .secondary) {
                    toolkit.select(.wifiAnalyzer)
                }
            }

            // Gateway, its MAC and the DNS verdict describe the active link,
            // not Wi-Fi: keep them on screen when Ethernet carries traffic.
            Divider()

            HStack(spacing: DesignToken.Spacing.card) {
                fact(
                    title: "Gateway", value: gateway.gatewayIP ?? "—",
                    detail: gateway.gatewayMAC)
                fact(
                    title: "DNS", value: dnsShortValue,
                    detail: gateway.resolverCheck.verdict == .unknown ? resolverLine : nil, tone: dnsTone)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var internetCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Internet")
                Spacer()
                StatusPill(text: connectivity.verdict.title, tone: connectivityTone)
            }

            if let latency = connectivity.latencyMilliseconds {
                HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                    Text(ToolkitFormat.milliseconds(Double(latency)))
                        .font(Theme.Typography.displayNumber)
                        .monospacedDigit()
                    Text("Latency")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            if connectivity.verdict == .unknown, connectivity.lastCheckedAt == nil {
                Label("Wi-Fi link, gateway, DNS, HTTPS and latency", systemImage: "network")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(Theme.Typography.bodyText)
                    .foregroundColor(.secondary)
            }
            if let checked = connectivity.lastCheckedAt {
                Text(checkedLine(checked))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()
            HStack(spacing: DesignToken.Spacing.card) {
                Button {
                    toolkit.select(.securityWatch)
                } label: {
                    fact(title: "VPN", value: vpnValue, detail: leakLine, tone: vpn.report.hasLeak ? .bad : .neutral)
                }.buttonStyle(.plain)
                if let ip = meter.publicIP {
                    fact(
                        title: "Public IP", value: ip,
                        detail: meter.publicCountry)
                }
            }

            Spacer(minLength: 0)
            ViewThatFits {
                HStack { checkActions }
                VStack(alignment: .leading) { checkActions }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var checkActions: some View {
        AppButton(
            "Check now", systemImage: "arrow.clockwise", tone: .primary,
            isBusy: connectivity.isChecking,
            isEnabled: !connectivity.isChecking
        ) {
            Task { await connectivity.checkNow() }
        }
        AppButton("Internet Check", tone: .secondary) {
            toolkit.select(.internetCheck)
        }
    }

    private var connectivityTone: StatusTone {
        switch connectivity.verdict {
        case .online: return .good
        case .captivePortal: return .warning
        case .offline: return .bad
        case .unknown: return .neutral
        }
    }

    private var automationTone: StatusTone {
        guard automation.isEnabled else { return .neutral }
        return automation.isPaused ? .warning : .good
    }

    private var dnsShortValue: String {
        switch gateway.resolverCheck.verdict {
        case .match: return String(localized: "Match")
        case .mismatch: return String(localized: "Mismatch")
        case .unknown: return "—"
        }
    }

    private var dnsTone: StatusTone {
        switch gateway.resolverCheck.verdict {
        case .match: return .good
        case .mismatch: return .bad
        case .unknown: return .neutral
        }
    }

    private var resolverLine: String {
        switch gateway.resolverCheck.verdict {
        case .match: return String(localized: "Public resolver agrees")
        case .mismatch: return String(localized: "Answers differ")
        case .unknown: return String(localized: "Not checked yet")
        }
    }

    private var vpnValue: String {
        guard vpn.report.vpn.isUp else { return String(localized: "Off") }
        return vpn.report.vpn.interfaceLabel ?? String(localized: "On")
    }

    private var leakLine: String {
        if vpn.report.hasLeak { return String(localized: "Leak reported") }
        guard vpn.report.vpn.isUp else { return String(localized: "No tunnel in use") }
        return String(localized: "No leaks")
    }

    private var scanLine: String {
        guard let last = analyzer.lastScanDate else { return String(localized: "No scan yet") }
        return String(localized: "Last scan") + " " + timestampText(last)
    }

    /// Time only for today's measurement, an explicit date for older data.
    private func timestampText(_ date: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: Date()) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: - Workload suitability

    private var workloadInput: WorkloadInput {
        // A week-old or other-AP measurement must not produce a confident
        // verdict for the live link. Refresh is the only honest advice.
        guard let match = latestSpeedMatch, !match.isStale else { return .empty }
        return WorkloadInput(
            latencyMilliseconds: match.report.latencyMilliseconds
                ?? connectivity.latencyMilliseconds.map(Double.init),
            jitterMilliseconds: nil,
            lossPercent: nil,
            downloadMbps: match.report.downloadMbps)
    }

    /// G37: whether the measured latency and downlink rate suit calls, gaming
    /// and streaming, with the same thresholds the tests pin.
    private var workloadCard: some View {
        let results = WorkloadAssessor.assess(workloadInput)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Workload")
                    Spacer()
                    if let match = latestSpeedMatch, let download = match.report.downloadMbps {
                        Text(
                            verbatim: String(
                                format: String(localized: "Speed test · %@"),
                                match.report.testedAt.formatted(date: .abbreviated, time: .shortened)
                                    + " · "
                                    + String(format: String(localized: "%.0f Mbps down"), download))
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                    }
                }
                if let match = latestSpeedMatch, match.isStale {
                    Text("Stale measurement — run a speed test again")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if results.allSatisfy({ $0.verdict == .insufficient }) {
                    Text(
                        "Not enough data yet: enable the connectivity check or run a speed test."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(results) { result in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Text(title(for: result.profile))
                                .font(.caption)
                            Spacer(minLength: DesignToken.Spacing.small)
                            StatusPill(
                                text: verdictText(result.verdict),
                                tone: verdictTone(result.verdict))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .dashboardLink { toolkit.select(.speedTest) }
    }

    private func title(for profile: WorkloadProfile) -> LocalizedStringKey {
        switch profile {
        case .videoCall: return "Video calls"
        case .gaming: return "Gaming"
        case .streaming: return "Streaming"
        }
    }

    private func verdictText(_ verdict: WorkloadVerdict) -> String {
        switch verdict {
        case .suits: return String(localized: "Suits")
        case .marginal: return String(localized: "Marginal")
        case .poor: return String(localized: "Poor")
        case .insufficient: return String(localized: "Not enough data")
        }
    }

    private func verdictTone(_ verdict: WorkloadVerdict) -> StatusTone {
        switch verdict {
        case .suits: return .good
        case .marginal: return .warning
        case .poor: return .bad
        case .insufficient: return .neutral
        }
    }

    // MARK: - Live throughput and uptime

    private var throughputCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Live throughput")
                Spacer()
                if let rate = meter.primaryRate {
                    Text(verbatim: "\(TrafficByteFormat.string(UInt64(rate.totalBytesPerSecond)))/s")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }
            if meter.samples.count < 2 {
                Text("Not sampled yet")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .center)
            } else {
                DashboardSparkline(samples: meter.samples)
                    .frame(height: 46)
            }
            HStack(spacing: DesignToken.Spacing.card) {
                rateColumn(
                    title: "Download", icon: "arrow.down",
                    value: meter.primaryRate?.receivedBytesPerSecond)
                rateColumn(
                    title: "Upload", icon: "arrow.up",
                    value: meter.primaryRate?.sentBytesPerSecond)
                Spacer()
            }
            Spacer(minLength: 0)
            Divider()
            HStack {
                fact(
                    title: "Traffic today", value: TrafficByteFormat.string(accounting.volume(.today).total),
                    detail: nil)
                Spacer()
                AppButton("Traffic", systemImage: "arrow.up.arrow.down", tone: .quiet) {
                    toolkit.select(.processTraffic)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rateColumn(title: LocalizedStringKey, icon: String, value: Double?) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            HStack(spacing: DesignToken.Spacing.tight) {
                Image(systemName: icon)
                    .font(DesignToken.Typography.badge)
                Text(title)
                    .font(.caption2)
            }
            .foregroundColor(.secondary)
            Text(
                value.map { "\(TrafficByteFormat.string(UInt64($0)))/s" } ?? "—"
            )
            .font(.caption.monospacedDigit())
        }
    }

    private var uptimeCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Uptime")
                    Spacer()
                    AppButton("Open", tone: .quiet) {
                        toolkit.select(.uptimeMonitor)
                    }
                }
                if uptime.targets.isEmpty {
                    Text("No targets yet")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .center)
                } else {
                    ForEach(uptime.targets.prefix(3)) { target in
                        let state = uptime.state(for: target)
                        HStack(spacing: DesignToken.Spacing.small) {
                            Circle()
                                .fill(uptimeTone(state).color)
                                .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                            Text(target.name)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer()
                            Text(uptimeDetail(state))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity)
    }

    private func uptimeTone(_ state: UptimeTargetState) -> StatusTone {
        switch state.isUp {
        case true?: return .good
        case false?: return .bad
        case nil: return .neutral
        }
    }

    private func uptimeDetail(_ state: UptimeTargetState) -> String {
        if let percent = state.uptimePercent {
            return String(format: "%.1f%%", percent)
        }
        if let latency = state.averageLatencyMilliseconds {
            return ToolkitFormat.milliseconds(latency)
        }
        return String(localized: "No checks yet")
    }

    // MARK: - Wi-Fi landscape

    private func inspect(_ network: NetworkModel) {
        // Overview reads the full set, so a local analyzer filter may hide this
        // row. Clear the filter only when needed so the same BSSID is selected.
        if !analyzer.networks.contains(where: { $0.id == network.id }) {
            analyzer.clearAllFilters()
            analyzer.applyFilters()
        }
        analyzer.selectedNetworkId = network.id
        uiState.selectedBottomTab = WiFiPanel.profile.rawValue
        toolkit.select(.wifiAnalyzer)
    }

    private var wifiRow: some View {
        // The dashboard reads the full measurement set, not the table's visible
        // projection, and keeps its own band/channel drill-down local.
        let drilldown = OverviewWiFiDrilldown(
            networks: analyzer.allNetworks,
            selectedBand: selectedBand,
            selectedChannel: selectedChannel)
        let networks = drilldown.networks
        let connectedID = connected?.id
        let counts = drilldown.countsByBand
        let bands = drilldown.availableBands
        let band = drilldown.effectiveBand
        let groups = drilldown.groups
        let selection = drilldown.effectiveChannel
        let rows = drilldown.rows
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                HStack {
                    SectionLabel("Wi-Fi Analyzer")
                    Text(scanLine).font(.caption).foregroundColor(.secondary)
                    Spacer()
                    if !bands.isEmpty {
                        Picker(
                            "Band",
                            selection: Binding(
                                get: { band },
                                set: {
                                    selectedBand = $0; selectedChannel = nil
                                }
                            )
                        ) {
                            Text("All bands").tag(WiFiBand?.none)
                            ForEach(bands, id: \.self) { option in
                                Text(verbatim: "\(bandLegendTitle(option)) · \(counts[option] ?? 0)").tag(
                                    Optional(option))
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    AppButton("Open", systemImage: "arrow.up.right", tone: .quiet) { toolkit.select(.wifiAnalyzer) }
                }
                if !networks.isEmpty {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Text(
                            String(
                                format: String(localized: "Showing %lld of %lld networks"),
                                rows.count, networks.count)
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        if drilldown.hasFilter {
                            Button {
                                selectedBand = nil
                                selectedChannel = nil
                            } label: {
                                Label(
                                    filterBreadcrumb(band: band, channel: selection),
                                    systemImage: "xmark.circle.fill")
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundColor(.accentColor)
                            .accessibilityLabel(
                                Text(
                                    filterBreadcrumb(band: band, channel: selection) + ", "
                                        + String(localized: "Clear")))
                        }
                        Spacer(minLength: 0)
                    }
                }
                if networks.isEmpty {
                    Text("No networks in this scan")
                        .font(Theme.Typography.bodyText).foregroundColor(.secondary)
                } else {
                    HStack(alignment: .top, spacing: DesignToken.Spacing.section) {
                        channelChart(groups, selection: selection)
                        Divider()
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                            HStack {
                                SectionLabel("Networks")
                                Text(verbatim: "\(rows.count)").font(.caption).foregroundColor(.secondary)
                                Spacer()
                            }
                            ScrollView {
                                LazyVStack(spacing: DesignToken.Spacing.tight) {
                                    ForEach(rows) { network in
                                        Button {
                                            inspect(network)
                                        } label: {
                                            HStack {
                                                Circle().fill(AppPalette.band(network.band)).frame(
                                                    width: DesignToken.Layout.statusDot,
                                                    height: DesignToken.Layout.statusDot)
                                                Text(analyzer.displayName(for: network)).lineLimit(1).truncationMode(
                                                    .middle)
                                                if network.id == connectedID {
                                                    Image(systemName: "checkmark.circle.fill").foregroundColor(
                                                        AppPalette.ok)
                                                }
                                                Spacer()
                                                Text(verbatim: "\(network.channel)").foregroundColor(.secondary)
                                                LevelBar(
                                                    fraction: levelFraction(for: network),
                                                    color: signalTone(network.signal).color
                                                )
                                                .frame(width: 54)
                                                Text(verbatim: "\(network.signal) dBm").monospacedDigit()
                                                Image(systemName: "chevron.right").foregroundColor(.secondary)
                                            }
                                            .font(Theme.Typography.bodyText)
                                            .padding(.vertical, DesignToken.Spacing.tight)
                                            .contentShape(Rectangle())
                                        }.buttonStyle(.plain).help("Open Wi-Fi Analyzer")
                                    }
                                }
                            }.frame(height: 136)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func filterBreadcrumb(band: WiFiBand?, channel: SupportedChannel?) -> String {
        var parts: [String] = []
        if let band { parts.append(bandLegendTitle(band)) }
        if let channel {
            parts.append("\(String(localized: "Channel")) \(channel.channel)")
        }
        return parts.joined(separator: " · ")
    }

    private func channelChart(_ groups: [SupportedChannel: [NetworkModel]], selection: SupportedChannel?) -> some View {
        let channels = groups.keys.sorted {
            $0.band == $1.band ? $0.channel < $1.channel : $0.band.sortOrder < $1.band.sortOrder
        }
        let peak = groups.values.map(\.count).max() ?? 1
        return VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            SectionLabel("Networks by channel")
            if channels.isEmpty {
                Text("Not enough data").foregroundColor(.secondary)
            } else {
                GeometryReader { geometry in
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .bottom, spacing: 0) {
                            ForEach(channels) { channel in
                                let count = groups[channel]?.count ?? 0
                                let color = AppPalette.band(channel.band)
                                Button {
                                    selectedChannel = selection == channel ? nil : channel
                                } label: {
                                    VStack(spacing: DesignToken.Spacing.tight) {
                                        Text(verbatim: "\(count)").foregroundColor(.secondary)
                                        RoundedRectangle(cornerRadius: Theme.Radius.tiny)
                                            .fill(color)
                                            .frame(width: 24, height: 76 * CGFloat(count) / CGFloat(peak))
                                        Text(verbatim: "\(channel.channel)").fontWeight(.semibold)
                                    }
                                    .font(.caption.monospacedDigit())
                                    .frame(
                                        width: max(36, geometry.size.width / CGFloat(channels.count)), height: 122,
                                        alignment: .bottom
                                    )
                                    .opacity(selection == nil || selection == channel ? 1 : 0.4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(
                                    Text(
                                        "\(bandLegendTitle(channel.band)) · \(String(localized: "Channel")) \(channel.channel)"
                                    )
                                )
                                .accessibilityValue(Text(String(format: String(localized: "%lld networks"), count)))
                                .accessibilityAddTraits(selection == channel ? .isSelected : [])
                                .help(
                                    Text(
                                        "\(bandLegendTitle(channel.band)) · \(String(localized: "Channel")) \(channel.channel)"
                                    ))
                            }
                        }
                    }
                }.frame(height: 136)
            }
        }.frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private var actionRow: some View {
        let tools: [ToolboxTool] = [.wifiAnalyzer, .ping, .dnsLookup, .speedTest, .openConnections, .lanScanner]
            .filter { $0.isAvailable }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 142))], spacing: DesignToken.Spacing.small) {
            ForEach(tools) { tool in
                Button {
                    toolkit.select(tool)
                } label: {
                    Label(tool.title, systemImage: tool.icon)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .help(tool.title)
            }
        }
    }

    private var linkCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Link automation")
                    Spacer()
                    StatusPill(
                        text: automation.isEnabled
                            ? (automation.isPaused
                                ? String(localized: "Paused") : String(localized: "On"))
                            : String(localized: "Off"),
                        tone: automationTone)
                }
                if automation.wiredConnected {
                    Text(verbatim: automation.wiredInterface ?? "")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
                Text(wifiAutomationLine)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var wifiAutomationLine: String {
        guard automation.isEnabled else {
            return String(localized: "Off. Enable it in Settings → General to turn Wi-Fi off while a cable is up.")
        }
        switch automation.wifiPowerOn {
        case true?: return String(localized: "Wi-Fi is on")
        case false?: return String(localized: "Wi-Fi is off, Ethernet carries traffic")
        case nil: return String(localized: "Wi-Fi state unknown")
        }
    }

    // MARK: - Small pieces

    private func chip(title: String, value: String, tone: StatusTone) -> some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(verbatim: value)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundColor(tone.color)
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.tight)
        .background(
            RoundedRectangle(cornerRadius: DesignToken.Radius.badge)
                .fill(DesignToken.Surface.controlFill))
    }

    private func signalChip(_ network: NetworkModel) -> some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: "cellularbars")
                .font(DesignToken.Typography.badge)
            Text(verbatim: "\(network.signal) dBm")
                .font(.caption2.monospacedDigit().weight(.semibold))
        }
        .foregroundColor(.secondary)
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.tight)
        .background(
            RoundedRectangle(cornerRadius: DesignToken.Radius.badge)
                .fill(DesignToken.Surface.controlFill))
    }

    private func fact(
        title: LocalizedStringKey, value: String, detail: String?, tone: StatusTone = .neutral
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .foregroundColor(tone == .neutral ? .primary : tone.color)
                .font(.caption.monospacedDigit().weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(tone == .neutral ? .secondary : tone.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    // MARK: - Helpers

    /// -100…-30 dBm mapped to 0…1 for the compact bar.
    private func levelFraction(for network: NetworkModel) -> Double {
        let clamped = min(max(Double(network.signal), -100), -30)
        return (clamped + 100) / 70
    }

    private func checkedLine(_ date: Date) -> String {
        return String(localized: "Checked at") + " " + timestampText(date)
    }
}

/// A proportion-filled capsule for signal strength.
private struct LevelBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(DesignToken.Surface.trackFill)
                Capsule()
                    .fill(color)
                    .frame(width: max(6, geometry.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A minimal line chart for the meter's rolling samples; no axes, no labels,
/// because the card already prints the numbers.
private struct DashboardSparkline: View {
    let samples: [Double]

    var body: some View {
        GeometryReader { geometry in
            let peak = max(samples.max() ?? 1, 1)
            Path { path in
                for (index, sample) in samples.enumerated() {
                    let x = geometry.size.width * CGFloat(index) / CGFloat(max(samples.count - 1, 1))
                    let y = geometry.size.height * (1 - CGFloat(sample / peak))
                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: Theme.Stroke.emphasis, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Whole-card hit target

/// Makes a dashboard card the navigation target itself: the whole card reacts
/// on hover and opens the tool on a click, instead of only the button in its
/// corner.
private struct DashboardLink: ViewModifier {
    let action: () -> Void
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
            .onTapGesture(perform: action)
            .onHover { isHovering = $0 }
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .strokeBorder(
                        isHovering ? Theme.Surface.tintStroke(.accentColor) : .clear,
                        lineWidth: Theme.Stroke.emphasis
                    )
                    .allowsHitTesting(false)
            )
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }
}

extension View {
    func dashboardLink(_ action: @escaping () -> Void) -> some View {
        modifier(DashboardLink(action: action))
    }
}
