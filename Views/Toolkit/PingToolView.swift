import AppKit
import Accessibility
import Charts
import SwiftUI
import LanFiCore

struct PingToolView: View {
    @ObservedObject var model: PingToolModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let stats = model.statistics {
                    metrics(stats)
                    if !stats.samples.isEmpty {
                        chart(stats)
                        samplesTable(stats)
                    }
                } else if !model.isRunning, model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "dot.radiowaves.left.and.right",
                        title: "Ping a host",
                        message:
                            "ICMP or TCP probes, live round-trip times, loss and jitter. Try 1.1.1.1 or your router."
                    )
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                // Row 1: input only. The address never shares a row with the
                // action buttons, so a long host name cannot squeeze Run/Stop.
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, isRunning: model.isRunning,
                        onSubmit: { model.run() })
                    Picker("Transport", selection: $model.transport) {
                        ForEach(PingTransport.allCases) { transport in
                            Text(transport.title).tag(transport)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthMedium)
                    if model.transport == .tcp {
                        TextField("Port", text: $model.portText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                        Menu {
                            Button("443 — HTTPS") { model.portText = "443" }
                            Button("80 — HTTP") { model.portText = "80" }
                            Button("22 — SSH") { model.portText = "22" }
                            Button("53 — DNS") { model.portText = "53" }
                            Button("8080 — HTTP Alt") { model.portText = "8080" }
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .appMenuStyle()
                        .help("Port presets")
                        .accessibilityLabel("Port presets")
                    }
                    Spacer(minLength: 0)
                }
                // Row 2: primary action first, then secondary actions and the
                // stable status zone on the trailing edge.
                HStack(spacing: DesignToken.Spacing.compact) {
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Run", tone: .primary) {
                            model.run()
                        }
                    }
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(model.statistics == nil)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.samples.isEmpty && model.errorMessage == nil)
                    Spacer(minLength: DesignToken.Spacing.small)
                    ToolkitStatusLine(
                        text: statusText, tone: statusTone, isRunning: model.isRunning,
                        progress: runProgress)
                }
                // Row 3: probe options stay together and wrap to their own row.
                HStack(spacing: DesignToken.Layout.contentPadding) {
                    Toggle("Continuous", isOn: $model.continuous)
                        .font(.caption)
                        .fixedSize()
                    if model.continuous {
                        // The actual plan: run until Stop, not the disabled count.
                        Text("Until stopped")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize()
                    } else {
                        Stepper(value: $model.count, in: 1...10_000) {
                            Text("Probes: \(model.count)")
                                .font(.caption)
                        }
                        .fixedSize()
                    }
                    Stepper(value: $model.interval, in: 0.1...5, step: 0.1) {
                        Text(
                            String(
                                format: String(localized: "Interval: %.1f s"),
                                model.interval)
                        )
                        .font(.caption)
                    }
                    .fixedSize()
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var runProgress: Double? {
        guard model.isRunning, !model.continuous else { return nil }
        return ToolkitProgress.fraction(completed: model.samples.count, total: model.count)
    }

    private var statusText: String {
        if model.isRunning { return String(localized: "Pinging…") }
        guard let stats = model.statistics else { return String(localized: "Ready") }
        return String(
            format: String(localized: "Replies: %lld/%lld · %lld%% loss"),
            stats.received, stats.transmitted, Int(stats.packetLossPercent))
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        guard let stats = model.statistics else { return .neutral }
        if stats.received == 0 { return .bad }
        return stats.packetLossPercent > 0 ? .warning : .good
    }

    private func metrics(_ stats: PingStatistics) -> some View {
        ToolkitCard {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 105), spacing: DesignToken.Spacing.card)],
                alignment: .leading,
                spacing: DesignToken.Spacing.compact
            ) {
                ToolkitMetric(title: "Minimum", value: ToolkitFormat.milliseconds(stats.minMilliseconds))
                ToolkitMetric(title: "Average", value: ToolkitFormat.milliseconds(stats.averageMilliseconds))
                ToolkitMetric(title: "Maximum", value: ToolkitFormat.milliseconds(stats.maxMilliseconds))
                ToolkitMetric(title: "Jitter", value: ToolkitFormat.milliseconds(stats.jitterMilliseconds))
                ToolkitMetric(
                    title: "Packet loss",
                    value: String(format: "%.0f%%", stats.packetLossPercent),
                    tint: stats.packetLossPercent > 0 ? AppPalette.warning : AppPalette.ok)
                ToolkitMetric(title: "Replies", value: "\(stats.received)/\(stats.transmitted)")
            }
        }
    }

    private func chart(_ stats: PingStatistics) -> some View {
        let points = PingChartSeries.points(from: stats)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("Round trip")
                Chart {
                    ForEach(points) { point in
                        LineMark(
                            x: .value("Probe", point.sequence),
                            y: .value("RTT", point.rttMilliseconds),
                            series: .value("Segment", "s\(point.segment)")
                        )
                        .interpolationMethod(.monotone)
                        PointMark(
                            x: .value("Probe", point.sequence),
                            y: .value("RTT", point.rttMilliseconds)
                        )
                        .symbolSize(18)
                    }
                }
                .chartXAxis { chartAxis }
                .chartYAxis { chartAxis }
                .chartYAxisLabel("ms", position: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityChartDescriptor(PingBarDescriptor(stats: stats))
                .accessibilityLabel("Round trip")
                .accessibilityValue(
                    String(
                        format: String(localized: "Replies: %lld/%lld · %lld%% loss"),
                        stats.received, stats.transmitted, Int(stats.packetLossPercent))
                )
                .frame(height: 150)
            }
        }
    }

    private var chartAxis: some AxisContent {
        AxisMarks { _ in
            AxisGridLine(stroke: ChartStyle.gridStroke)
                .foregroundStyle(ChartStyle.gridColor)
            AxisValueLabel()
                .font(ChartStyle.axisLabelFont)
                .foregroundStyle(ChartStyle.axisLabelColor)
        }
    }

    private func samplesTable(_ stats: PingStatistics) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Probes")
                    Spacer()
                    Text("\(stats.samples.count)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                // Column headers sort the table; the analyzer keeps its own
                // sort and filter controls.
                AppTable(columns: sampleColumns, rows: stats.samples, initialKey: "sequence")
                    .frame(height: min(CGFloat(stats.samples.count) * 24 + 28, 230))
            }
        }
    }

    private var sampleColumns: [AppTableColumn<PingSample>] {
        [
            AppTableColumn(
                id: "sequence", title: "#", minWidth: 44,
                value: { .number(Double($0.sequence)) },
                cell: { sample in
                    AnyView(
                        Text("\(sample.sequence)")
                            .font(.caption.monospacedDigit()))
                }),
            AppTableColumn(
                id: "rtt", title: "Round trip", minWidth: 90,
                value: { .number($0.rttMilliseconds) },
                cell: { sample in
                    AnyView(
                        Text(ToolkitFormat.milliseconds(sample.rttMilliseconds))
                            .font(.caption.monospacedDigit()))
                }),
            AppTableColumn(
                id: "status", title: "Status", minWidth: 160,
                value: { .text($0.succeeded ? "1" : "0") },
                cell: { sample in
                    AnyView(
                        Text(
                            sample.succeeded
                                ? String(localized: "Reply")
                                : (sample.error ?? String(localized: "No reply"))
                        )
                        .font(.caption)
                        .foregroundColor(sample.succeeded ? .secondary : AppPalette.warning))
                }),
        ]
    }

    /// VoiceOver audio graph for the round-trip chart: one point per answered
    /// probe in probe order, so the pitch follows the RTTs and lost probes are
    /// silent instead of reading as zero.
    private struct PingBarDescriptor: AXChartDescriptorRepresentable {
        let stats: PingStatistics

        func makeChartDescriptor() -> AXChartDescriptor {
            let points = stats.roundTripAccessibilityPoints
            let peak = points.map(\.rttMilliseconds).max() ?? 1
            let xAxis = AXNumericDataAxisDescriptor(
                title: "Probe",
                range: Double(points.first?.sequence ?? 1)...Double(max(points.last?.sequence ?? 1, 1)),
                gridlinePositions: []
            ) { value in "Probe \(Int(value))" }
            let yAxis = AXNumericDataAxisDescriptor(
                title: "RTT",
                range: 0...max(peak, 1),
                gridlinePositions: []
            ) { value in "\(Int(value.rounded())) milliseconds" }
            return AXChartDescriptor(
                title: "Round trip",
                summary: String(
                    format: String(localized: "Replies: %lld/%lld · %lld%% loss"),
                    stats.received, stats.transmitted, Int(stats.packetLossPercent)),
                xAxis: xAxis,
                yAxis: yAxis,
                additionalAxes: [],
                series: [
                    AXDataSeriesDescriptor(
                        name: stats.host,
                        isContinuous: true,
                        dataPoints: points.map { point in
                            AXDataPoint(
                                x: Double(point.sequence),
                                y: point.rttMilliseconds,
                                label: "Probe \(point.sequence), \(Int(point.rttMilliseconds.rounded())) milliseconds")
                        })
                ])
        }
    }

    private func copy() {
        guard let stats = model.statistics else { return }
        var lines = [
            "LanFi ping \(stats.host)",
            "Transmitted \(stats.transmitted), received \(stats.received), loss \(String(format: "%.0f", stats.packetLossPercent))%",
            "min \(ToolkitFormat.milliseconds(stats.minMilliseconds)) · avg \(ToolkitFormat.milliseconds(stats.averageMilliseconds)) · max \(ToolkitFormat.milliseconds(stats.maxMilliseconds)) · jitter \(ToolkitFormat.milliseconds(stats.jitterMilliseconds))",
            "",
        ]
        for sample in stats.samples {
            lines.append(
                "\(sample.sequence)\t\(ToolkitFormat.milliseconds(sample.rttMilliseconds))\t\(sample.succeeded ? "reply" : (sample.error ?? "no reply"))"
            )
        }
        Clipboard.copy(lines: lines)
    }
}
