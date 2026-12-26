import LanFiCore
import SwiftUI

/// Compact menu-bar sparkline: no axes, no labels, just the last samples.
struct MenuBarSparkline: View {
    let values: [Double]
    var tint: Color = .primary

    var body: some View {
        Canvas { context, size in
            let points = SparklineGeometry.points(values: values, in: size)

            guard let first = points.first else {
                guard let (start, end) = SparklineGeometry.baseline(in: size) else { return }
                var baseline = Path()
                baseline.move(to: start)
                baseline.addLine(to: end)
                context.stroke(
                    baseline,
                    with: .color(tint.opacity(ChartStyle.sparklineBaselineOpacity)),
                    style: ChartStyle.sparklineStroke)
                return
            }

            var line = Path()
            line.move(to: first)
            for point in points.dropFirst() {
                line.addLine(to: point)
            }

            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .color(tint.opacity(ChartStyle.sparklineFillOpacity)))
            context.stroke(line, with: .color(tint), style: ChartStyle.sparklineStroke)
        }
        .accessibilityHidden(true)
    }
}

/// The `MenuBarExtra` label: icon plus an optional live number and sparkline.
struct MenuBarLabel: View {
    @ObservedObject var meter: MenuBarMeterModel
    @ObservedObject var viewModel: AnalyzerViewModel
    @ObservedObject var diagnostics: DiagnosticsViewModel
    @ObservedObject var uptime: UptimeMonitor
    @ObservedObject var connectivity: ConnectivityWatchdog
    @ObservedObject var route: RouteMonitor

    @AppStorage(AppSettingsKey.menuBarStyle.rawValue) private var styleRaw = AppSettings.MenuBarMeterSettings.LabelStyle
        .iconAndGraph
        .rawValue
    @AppStorage(AppSettingsKey.menuBarMetric.rawValue) private var metricRaw = AppSettings.MenuBarMeterSettings.Metric
        .throughput
        .rawValue
    @AppStorage(AppSettingsKey.menuBarUnit.rawValue) private var unitRaw = AppSettings.MenuBarMeterSettings.Unit.bits
        .rawValue
    @AppStorage(AppSettingsKey.signalUnit.rawValue) private var signalUnitRaw = SignalDisplayMode.dbm.rawValue
    @AppStorage(AppSettingsKey.menuBarTemplate.rawValue) private var template = ""

    private var style: AppSettings.MenuBarMeterSettings.LabelStyle {
        AppSettings.MenuBarMeterSettings.LabelStyle(rawValue: styleRaw) ?? .iconAndGraph
    }

    private var metric: AppSettings.MenuBarMeterSettings.Metric {
        AppSettings.MenuBarMeterSettings.Metric(rawValue: metricRaw) ?? .throughput
    }

    private var unit: ThroughputFormatter.Unit {
        AppSettings.MenuBarMeterSettings.Unit(rawValue: unitRaw) == .bytes ? .bytes : .bits
    }

    private var showsGraph: Bool {
        style.showsGraph && (metric == .throughput || metric == .route)
    }

    private var showsNumber: Bool {
        style.showsNumber || (style.showsGraph && metric != .throughput)
    }

    private var signalMode: SignalDisplayMode {
        SignalDisplayMode(rawValue: signalUnitRaw) ?? .dbm
    }

    private var graphValues: [Double] {
        metric == .route
            ? route.samples.compactMap(\.destinationLatencyMilliseconds) : meter.samples
    }

    private var connected: NetworkModel? {
        viewModel.connectedNetwork
    }

    private var hasFreshSample: Bool {
        !MenuBarReading.isStale(
            lastSampleAt: meter.lastSampleAt, sampleInterval: meter.sampleInterval, now: Date())
    }

    private var throughputText: String {
        guard hasFreshSample else { return MenuBarReading.placeholder }
        return MenuBarReading.text(
            bytesPerSecond: meter.primaryRate?.totalBytesPerSecond, unit: unit)
    }

    private var metricText: String {
        switch metric {
        case .throughput:
            return throughputText
        case .signal:
            guard let connected else { return "—" }
            return NetworkColumnFormatter.formatSignal(connected.signal, mode: signalMode)
        case .quality:
            guard let connected, let metrics = viewModel.metrics(for: connected) else { return "—" }
            return "\(metrics.qualityScore)"
        case .latency:
            // The watchdog samples every few seconds, so the label reflects the
            // link now instead of the last manual diagnostics run.
            let latency =
                connectivity.latencyMilliseconds ?? diagnostics.publicLatencyMilliseconds
            guard let latency else { return "—" }
            return "\(latency)"
        case .route:
            // P3.2: the destination hop of the one continuous route monitor.
            guard let latency = route.samples.last?.destinationLatencyMilliseconds else {
                return "—"
            }
            return "\(Int(latency.rounded()))"
        }
    }

    /// G16: a non-empty template replaces the metric text; the icon and
    /// sparkline still follow the style picker.
    private var templateText: String? {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let quality = connected.flatMap { viewModel.metrics(for: $0)?.qualityScore }
        let latency = connectivity.latencyMilliseconds ?? diagnostics.publicLatencyMilliseconds
        let routeLatency = route.samples.last?.destinationLatencyMilliseconds
        return MenuBarTemplate.render(
            trimmed,
            values: [
                "N": connected?.displaySSID ?? "—",
                "C": connected.map { "\($0.channel)" } ?? "—",
                "W": connected.map { "\($0.channelWidthMHz)" } ?? "—",
                "B": connected?.band.label ?? "—",
                "S": connected.map { NetworkColumnFormatter.formatSignal($0.signal, mode: signalMode) }
                    ?? "—",
                "Q": quality.map(String.init) ?? "—",
                "T": throughputText,
                "L": latency.map { "\($0)" } ?? "—",
                "R": routeLatency.map { "\(Int($0.rounded()))" } ?? "—",
            ])
    }

    /// The menu-bar icon follows the watchdog verdict, so a dead WAN looks
    /// different from a healthy Wi-Fi link.
    private var statusSymbol: String {
        switch connectivity.verdict {
        case .offline: return "wifi.slash"
        case .captivePortal: return "lock.fill"
        case .online, .unknown:
            return uptime.downCount > 0 ? "exclamationmark.triangle" : "wifi"
        }
    }

    private var accessibilityText: String {
        if let templateText { return templateText }
        switch metric {
        case .throughput:
            return String(format: String(localized: "Throughput %@"), throughputText)
        case .signal:
            return String(format: String(localized: "Signal %@"), metricText)
        case .quality:
            return String(format: String(localized: "Quality %@"), metricText)
        case .latency:
            let verdict = connectivity.verdict
            let state = verdict == .unknown ? "" : ", \(verdict.title)"
            return String(format: String(localized: "Latency %@"), metricText) + state
        case .route:
            return String(format: String(localized: "Route latency %@"), metricText)
        }
    }

    private var accessibilityValue: String {
        if metric == .throughput, !hasFreshSample {
            return String(localized: "No recent measurement")
        }
        return showsGraph ? String(localized: "Sparkline shown") : ""
    }

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: statusSymbol)
                .symbolRenderingMode(.monochrome)
            if showsGraph {
                MenuBarSparkline(values: graphValues, tint: .primary)
                    .frame(
                        width: Theme.Layout.menuBarSparklineWidth,
                        height: Theme.Layout.menuBarSparklineHeight)
            }
            if let templateText {
                Text(verbatim: templateText)
                    .font(DesignToken.Typography.menuBarValue)
                    .monospacedDigit()
            } else if showsNumber {
                Text(verbatim: metricText)
                    .font(DesignToken.Typography.menuBarValue)
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(accessibilityValue)
    }
}
