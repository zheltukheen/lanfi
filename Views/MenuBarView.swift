import AppKit
import LanFiCore
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @ObservedObject var diagnostics: DiagnosticsViewModel
    @ObservedObject var uptime: UptimeMonitor
    @ObservedObject var meter: MenuBarMeterModel
    @ObservedObject var connectivity: ConnectivityWatchdog
    @ObservedObject var route: RouteMonitor
    @EnvironmentObject private var uiState: AppUIState
    @EnvironmentObject private var toolkit: ToolkitViewModel
    @AppStorage(AppSettingsKey.menuBarUnit.rawValue) private var unitRaw = "bits"

    private var unit: ThroughputFormatter.Unit {
        unitRaw == "bytes" ? .bytes : .bits
    }

    private var statusColor: Color {
        switch diagnostics.overall {
        case .pass: return AppPalette.ok
        case .warning: return AppPalette.warning
        case .fail: return AppPalette.danger
        default: return AppPalette.muted
        }
    }

    private var connected: NetworkModel? {
        viewModel.connectedNetwork
    }

    private var hasFreshSample: Bool {
        !MenuBarReading.isStale(
            lastSampleAt: meter.lastSampleAt, sampleInterval: meter.sampleInterval, now: Date())
    }

    private var downloadText: String {
        guard hasFreshSample else { return MenuBarReading.placeholder }
        return MenuBarReading.rate(
            bytesPerSecond: meter.primaryRate?.receivedBytesPerSecond, unit: unit)
    }

    private var uploadText: String {
        guard hasFreshSample else { return MenuBarReading.placeholder }
        return MenuBarReading.rate(
            bytesPerSecond: meter.primaryRate?.sentBytesPerSecond, unit: unit)
    }

    private var qualityScore: Int? {
        connected.flatMap { viewModel.metrics(for: $0)?.qualityScore }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            alerts

            HStack(alignment: .firstTextBaseline) {
                Text("LanFi").font(Theme.Typography.cardTitle)
                Spacer()
                Text("\(viewModel.allNetworks.count) networks")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            throughputCard
            linkCard
            connectivityCard
            routeCard
            latencyCard
            publicIPRow

            if !uptime.targets.isEmpty {
                HStack(spacing: DesignToken.Spacing.micro) {
                    Circle()
                        .fill(uptime.downCount > 0 ? AppPalette.danger : AppPalette.ok)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                    Text(
                        uptime.downCount > 0
                            ? "\(uptime.downCount) uptime target\(uptime.downCount == 1 ? "" : "s") down"
                            : "Uptime: all \(uptime.targets.count) up"
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    Spacer()
                    Button("Open") {
                        showTool(.uptimeMonitor)
                    }
                    .controlSize(.mini)
                }
            }

            if let best = viewModel.analysis.bestChannel(for: .band5) {
                Text("Recommended 5 GHz: channel \(best.channel) · \(best.widthMHz) MHz")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            Button {
                viewModel.refresh()
            } label: {
                Label("Refresh Now", systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r")

            Button {
                // D2: the menu-bar "Open" target is the all-band RF overview.
                AppRouter.shared.open(.wifiPanel(WiFiPanel.allBands.rawValue))
            } label: {
                Label("Open LanFi", systemImage: "macwindow")
            }

            Divider()

            Button {
                NSApp.terminate(nil)
            } label: {
                Label("Quit LanFi", systemImage: "power")
            }
            .keyboardShortcut("q")
        }
        .padding(DesignToken.Spacing.medium)
        .frame(width: Theme.Layout.menuBarWidth)
        .onAppear {
            meter.start()
            connectivity.start()
        }
    }

    // MARK: - Blocks

    @ViewBuilder
    private var alerts: some View {
        if !viewModel.menuBarAlerts.isEmpty {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                ForEach(viewModel.menuBarAlerts.prefix(3)) { alert in
                    AppBanner(
                        Text(alert.detail),
                        title: Text(alert.title),
                        tone: alert.severity == .critical
                            ? BannerTone.danger
                            : alert.severity == .warning ? .warning : .info,
                        icon: alert.severity == .critical
                            ? "exclamationmark.triangle.fill"
                            : alert.severity == .warning
                                ? "exclamationmark.circle.fill" : "info.circle.fill"
                    )
                }
            }
            .padding(DesignToken.Spacing.small)
        }
    }

    private var throughputCard: some View {
        AppCard(padding: DesignToken.Spacing.small) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                HStack(spacing: DesignToken.Spacing.micro) {
                    SectionLabel("Throughput")
                    Spacer()
                    if let primary = meter.primaryRate {
                        Text(primary.interfaceName)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    openButton(.networkMonitor)
                }
                MenuBarSparkline(values: meter.samples, tint: AppPalette.info)
                    .frame(height: Theme.Layout.sparklineHeight)
                HStack(spacing: DesignToken.Spacing.medium) {
                    StatTile(
                        value: downloadText,
                        label: "Download", tint: AppPalette.ok)
                    StatTile(
                        value: uploadText,
                        label: "Upload", tint: AppPalette.info)
                }
                if !hasFreshSample {
                    Text("No recent measurement")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var linkCard: some View {
        if let connected {
            AppCard(padding: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "wifi")
                        .foregroundColor(AppPalette.band(connected.band))
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text(connected.displaySSID)
                            .font(.caption.bold())
                            .lineLimit(1)
                        Text(
                            "\(connected.bandLabel) · Ch \(connected.channel) · \(connected.channelWidthMHz) MHz · \(connected.maxRateLabel) Mbit/s"
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        Text("\(connected.signal) dBm · SNR \(connected.snrLabel)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                        Text(qualityScore.map(String.init) ?? MenuBarReading.placeholder)
                            .font(Theme.Typography.leadingGlyph.weight(.semibold))
                            .foregroundColor(
                                qualityScore.map { AppPalette.quality($0) } ?? .secondary)
                        SectionLabel("Quality")
                    }
                    openButton(.wifiAnalyzer)
                }
            }
        } else {
            HStack(spacing: DesignToken.Spacing.micro) {
                Image(systemName: "wifi.slash").foregroundColor(.secondary)
                Text("Not connected to a Wi-Fi network")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var latencyCard: some View {
        AppCard(padding: DesignToken.Spacing.small) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack(spacing: DesignToken.Spacing.micro) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                    SectionLabel("Diagnostics")
                    Spacer()
                    Text(diagnostics.overall.label)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Button("Run") {
                        Task { await diagnostics.run() }
                    }
                    .controlSize(.mini)
                    .disabled(diagnostics.isRunning)
                    openButton(.internetCheck)
                }
                if diagnostics.latencyChecks.isEmpty {
                    Text("Run diagnostics to measure gateway and public latency.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(diagnostics.latencyChecks.prefix(3)) { check in
                        HStack(spacing: DesignToken.Spacing.micro) {
                            Circle()
                                .fill(check.status.color)
                                .frame(
                                    width: DesignToken.Layout.statusDotSmall, height: DesignToken.Layout.statusDotSmall)
                            Text(check.title)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(check.value)
                                .font(.caption2.monospacedDigit())
                        }
                    }
                }
            }
        }
    }

    private var connectivityCard: some View {
        AppCard(padding: DesignToken.Spacing.small) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack(spacing: DesignToken.Spacing.micro) {
                    Circle()
                        .fill(connectivityColor)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                    SectionLabel("Connectivity")
                    Spacer()
                    if connectivity.isChecking {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(connectivity.verdict.title)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Button("Check") {
                        Task { await connectivity.checkNow() }
                    }
                    .controlSize(.mini)
                    .disabled(connectivity.isChecking || !connectivity.isEnabled)
                    openButton(.internetCheck)
                }
                if !connectivity.isEnabled {
                    Text("Connectivity checks are off. Turn them on in Settings → General.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else if let latency = connectivity.latencyMilliseconds,
                    connectivity.verdict.isOnline,
                    let checkedAtText
                {
                    Text("\(latency) ms · checked \(checkedAtText)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                } else if let checkedAtText {
                    Text("Last checked \(checkedAtText)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var routeCard: some View {
        AppCard(padding: DesignToken.Spacing.small) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack(spacing: DesignToken.Spacing.micro) {
                    Circle()
                        .fill(route.isRunning ? AppPalette.ok : AppPalette.muted)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                    SectionLabel("Route")
                    Spacer()
                    if route.isRunning {
                        Text(route.target)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Button("Stop") { route.stop() }
                            .controlSize(.mini)
                    } else {
                        Text("Not monitoring")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button("Start") {
                            route.start(
                                host: route.target.isEmpty
                                    ? AnalysisTarget.shared.value : route.target)
                        }
                        .controlSize(.mini)
                    }
                    openButton(.routeMonitor)
                }
                if route.isRunning {
                    MenuBarSparkline(
                        values: route.samples.compactMap(\.destinationLatencyMilliseconds),
                        tint: AppPalette.ok
                    )
                    .frame(height: Theme.Layout.sparklineHeight)
                    HStack(spacing: DesignToken.Spacing.medium) {
                        StatTile(
                            value: ToolkitFormat.milliseconds(
                                route.samples.last?.destinationLatencyMilliseconds),
                            label: "Latest latency", tint: AppPalette.info)
                        StatTile(
                            value: "\(route.samples.count)",
                            label: "Samples",
                            tint: AppPalette.muted)
                    }
                } else {
                    Text("Open the Route Monitor tool to choose a destination.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var checkedAtText: String? {
        connectivity.lastCheckedAt.map {
            $0.formatted(date: .omitted, time: .standard)
        }
    }

    private var connectivityColor: Color {
        switch connectivity.verdict {
        case .online: return AppPalette.ok
        case .captivePortal: return AppPalette.warning
        case .offline: return AppPalette.danger
        case .unknown: return AppPalette.muted
        }
    }

    private var publicIPRow: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Image(systemName: "globe")
                    .foregroundColor(.secondary)
                if let ip = meter.publicIP {
                    Text(ip)
                        .font(.caption.monospaced())
                    if let country = meter.publicCountry, !country.isEmpty {
                        Text(country)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else if meter.isLookingUpPublicIP {
                    ProgressView().controlSize(.mini)
                } else {
                    Text("Public IP not checked")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(meter.publicIP == nil ? "Look up" : "Refresh") {
                    meter.refreshPublicIP()
                }
                .controlSize(.mini)
                .disabled(meter.isLookingUpPublicIP)
            }
            if let error = meter.publicIPError {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(AppPalette.danger)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Helpers

    /// Compact shortcut from a popover card to the screen behind the number.
    private func openButton(_ tool: ToolboxTool) -> some View {
        Button {
            openTool(tool)
        } label: {
            Image(systemName: "arrow.up.forward.square")
        }
        .buttonStyle(.borderless)
        .controlSize(.mini)
        .help(String(localized: "Open"))
        .accessibilityLabel("\(String(localized: "Open")) \(tool.title)")
    }

    /// Routes through the app-level owner, so the destination opens even when
    /// the main window was closed (D02).
    private func openTool(_ tool: ToolboxTool) {
        AppRouter.shared.open(.tool(tool))
    }

    private func showTool(_ tool: ToolboxTool) {
        openTool(tool)
    }
}
