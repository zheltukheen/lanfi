import Accessibility
import AppKit
import Charts
import SwiftUI
import LanFiCore

struct Iperf3ToolView: View {
    @ObservedObject var model: Iperf3ToolModel
    @State private var showingClearHistory = false

    private var presentation: Iperf3ToolPresentation {
        Iperf3ToolPresentation(
            host: model.host, portText: model.portText, direction: model.direction,
            duration: model.duration, report: model.report, isRunning: model.isRunning,
            isInstalled: model.isInstalled, isInstalling: model.isInstalling,
            installSucceeded: model.installSucceeded, installOutput: model.installOutput,
            errorMessage: model.errorMessage, history: model.history,
            selectedHistoryID: model.selectedHistoryID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if !model.isInstalled {
                    installHint
                }
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let report = model.report {
                    metrics(report)
                    chart(report)
                } else if !model.isRunning, model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "arrow.up.arrow.down",
                        title: "Measure a link with iperf3",
                        message:
                            "Runs the Homebrew iperf3 client against your own server and parses its JSON report. This is not a public speed test."
                    )
                }
                if !model.history.isEmpty {
                    historySection
                }
            }
            .appContentPadding()
        }
        .confirmationDialog(
            "Clear iperf3 history?",
            isPresented: $showingClearHistory,
            titleVisibility: .visible
        ) {
            Button("Clear history", role: .destructive) { model.clearHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every saved iperf3 run is deleted from this Mac.")
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, placeholder: "Server", maxWidth: 240,
                        isRunning: model.isRunning, onSubmit: { model.run() }
                    )
                    .disabled(model.isRunning)
                    TextField("5201", text: $model.portText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .disabled(model.isRunning)
                    Menu {
                        if model.savedServers.isEmpty {
                            Text("No saved servers")
                        }
                        ForEach(model.savedServers) { server in
                            Menu(server.name) {
                                Button("Use") { model.applyServer(server) }
                                Button("Remove", role: .destructive) {
                                    model.removeServer(server)
                                }
                            }
                        }
                        Divider()
                        Button("Save current server") { model.saveCurrentServer() }
                    } label: {
                        Label("Saved servers", systemImage: "bookmark")
                    }
                    .appMenuStyle()
                    .disabled(model.isRunning)
                    Spacer()
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Run", tone: .primary) { model.run() }
                    }
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(presentation.exportText.isEmpty)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(
                            model.report == nil && model.errorMessage == nil
                                && model.selectedHistoryID == nil)
                    StatusPill(
                        text: presentation.measurementStatusText,
                        tone: measurementTone)
                }
                HStack(spacing: DesignToken.Spacing.card) {
                    Picker("Direction", selection: $model.direction) {
                        ForEach(Iperf3Direction.allCases) { direction in
                            Text(direction.title).tag(direction)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 230)
                    .disabled(model.isRunning)
                    Stepper(value: $model.duration, in: 1...120) {
                        Text("\(model.duration) s")
                            .font(.caption)
                    }
                    .fixedSize()
                    .disabled(model.isRunning)
                    Spacer()
                }
                Text(
                    verbatim: String(
                        format: String(
                            localized: "Editable endpoint: %@ · Last measured: %@ · %@"),
                        presentation.editableEndpointText, presentation.measuredEndpointText,
                        presentation.directionNote)
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Text(
                    "Needs an iperf3 server on the target. Nothing is measured against a third-party speed-test service."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private var installHint: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: "terminal")
                    .foregroundColor(AppPalette.warning)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("iperf3 is not installed")
                        .font(Theme.Typography.captionEmphasis)
                    Text(
                        "Install it with one click. LanFi uses Homebrew and enables Run as soon as the client is available."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                Spacer()
                StatusPill(text: presentation.installStatusText, tone: installTone)
                if model.isInstalling {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    AppButton(
                        model.installSucceeded == false ? "Try Again" : "Install iperf3",
                        systemImage: "arrow.down.circle", tone: .primary
                    ) {
                        model.install()
                    }
                }
            }
            if let output = model.installOutput, !output.isEmpty {
                Text(output)
                    .font(Theme.Typography.codeCaptionSmall)
                    .foregroundColor(model.installSucceeded == true ? .secondary : AppPalette.warning)
                    .lineLimit(8)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: DesignToken.Spacing.small) {
                AppButton("Copy brew command", tone: .quiet) {
                    Clipboard.copy(ToolInstaller.command(for: "iperf3"))
                }
                Text("Homebrew is required; a server must run on the target.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding(DesignToken.Spacing.compact)
        .background(
            DesignToken.Surface.warningFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private var measurementTone: StatusTone {
        switch presentation.measurementPhase {
        case .idle: return .neutral
        case .running: return .running
        case .done: return .good
        case .failed: return .bad
        }
    }

    private var installTone: StatusTone {
        switch presentation.installPhase {
        case .installed: return .good
        case .missing: return .warning
        case .installing: return .running
        case .failed: return .bad
        }
    }

    private func metrics(_ report: Iperf3Report) -> some View {
        let metrics = presentation.metrics ?? Iperf3MetricsPresentation(report: report)
        return ToolkitCard {
            HStack(spacing: DesignToken.Spacing.sheet) {
                ToolkitMetric(
                    title: LocalizedStringKey(metrics.headlineTitle),
                    value: metrics.headlineText,
                    tint: .accentColor)
                ToolkitMetric(title: "Sent", value: metrics.sentText)
                ToolkitMetric(title: "Received", value: metrics.receivedText)
                ToolkitMetric(title: "Duration", value: metrics.durationText)
                ToolkitMetric(title: "Measured endpoint", value: metrics.endpointText)
            }
        }
    }

    private func chart(_ report: Iperf3Report) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Throughput")
                if report.intervals.isEmpty {
                    Text("iperf3 returned no interval samples.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Chart(report.intervals) { interval in
                        LineMark(
                            x: .value("Time", interval.end),
                            y: .value("Mbps", interval.megabitsPerSecond)
                        )
                        .interpolationMethod(.monotone)
                        PointMark(
                            x: .value("Time", interval.end),
                            y: .value("Mbps", interval.megabitsPerSecond)
                        )
                        .symbolSize(16)
                    }
                    .chartYAxisLabel("Mbps")
                    .accessibilityChartDescriptor(Iperf3ChartDescriptor(report: report))
                    .frame(height: 190)
                }
            }
        }
    }

    private var historySection: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("History")
                    Spacer()
                    AppButton("Clear history", tone: .quiet) { showingClearHistory = true }
                        .font(.caption2)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "when", title: "When", minWidth: 120,
                            value: { .number($0.testedAt.timeIntervalSince1970) }
                        ) { measurement in
                            Text(
                                measurement.testedAt.formatted(
                                    date: .abbreviated, time: .shortened)
                            )
                            .font(.caption2)
                        },
                        AppTableColumn(
                            id: "server", title: "Server", minWidth: 150,
                            value: { .text($0.host) }
                        ) { measurement in
                            Text("\(measurement.host):\(measurement.port)")
                                .font(.caption.monospaced())
                        },
                        AppTableColumn(
                            id: "direction", title: "Direction", minWidth: 90,
                            value: { .text($0.direction.title) }
                        ) { measurement in
                            Text(measurement.direction.title)
                                .font(.caption)
                        },
                        AppTableColumn(
                            id: "mbps", title: "Mbps", minWidth: 70,
                            value: { .number($0.headlineMegabitsPerSecond) }
                        ) { measurement in
                            Text(
                                measurement.headlineMegabitsPerSecond.map {
                                    String(format: "%.0f", $0)
                                } ?? "—"
                            )
                            .font(.caption.monospacedDigit())
                        },
                    ],
                    rows: model.history, initialKey: "when", ascending: false,
                    selection: $model.selectedHistoryID
                )
                .frame(height: min(CGFloat(model.history.count) * 26 + 40, 240))
            }
        }
    }

    private func copy() {
        let text = presentation.exportText
        guard !text.isEmpty else { return }
        Clipboard.copy(text)
    }
}

/// VoiceOver audio graph for the throughput chart: one continuous series,
/// one point per interval. The pitch follows the measured rate over time.
private struct Iperf3ChartDescriptor: AXChartDescriptorRepresentable {
    let report: Iperf3Report

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = report.accessibilityPoints
        let peak = points.map(\.mbps).max() ?? 0
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Mbps",
            range: 0...max(peak, 1),
            gridlinePositions: []
        ) { value in String(format: "%.0f Mbps", value) }
        let last = points.last?.seconds ?? 1
        let xAxis = AXNumericDataAxisDescriptor(
            title: String(localized: "Time"),
            range: 0...max(last, 1),
            gridlinePositions: []
        ) { value in String(format: "%.0f s", value) }
        let title = String(localized: "Throughput")
        return AXChartDescriptor(
            title: title,
            summary: String(
                format: String(localized: "Throughput %lld intervals, peak %.0f Mbps"),
                points.count, peak),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: title,
                    isContinuous: true,
                    dataPoints: points.map { point in
                        AXDataPoint(
                            x: point.seconds,
                            y: point.mbps,
                            label: String(format: "%.1f s, %.1f Mbps", point.seconds, point.mbps))
                    })
            ])
    }
}
