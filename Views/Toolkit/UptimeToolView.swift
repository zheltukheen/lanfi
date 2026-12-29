import Accessibility
import Charts
import SwiftUI
import LanFiCore

struct UptimeToolView: View {
    @ObservedObject var monitor: UptimeMonitor
    @State private var pendingRemoval: [UptimeTarget] = []

    private var selectedTarget: UptimeTarget? { monitor.selectedTarget }

    var body: some View {
        HStack(spacing: 0) {
            targetList
                .frame(width: 250)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $monitor.isAddingTarget) {
            UptimeAddTargetView { name, address, kind, interval in
                monitor.add(name: name, address: address, kind: kind, intervalMinutes: interval)
            }
        }
        .onAppear { monitor.ensureSelection() }
        .onChange(of: monitor.targets) { _ in monitor.ensureSelection() }
        .confirmationDialog(
            removalTitle,
            isPresented: Binding(
                get: { !pendingRemoval.isEmpty },
                set: { if !$0 { pendingRemoval = [] } }),
            presenting: pendingRemoval
        ) { targets in
            Button(removalActionTitle(for: targets.count), role: .destructive) {
                remove(targets)
            }
            Button("Cancel", role: .cancel) { pendingRemoval = [] }
        } message: { targets in
            Text(
                targets.count == 1
                    ? String(localized: "Its check history is deleted too.")
                    : String(localized: "Their check history is deleted too.")
            )
        }
    }

    private var removalTitle: String {
        if pendingRemoval.count <= 1 {
            return String(localized: "Remove target?")
        }
        return String(
            format: String(localized: "Remove %lld targets?"), pendingRemoval.count)
    }

    private func removalActionTitle(for count: Int) -> String {
        if count <= 1 { return String(localized: "Remove target") }
        return String(format: String(localized: "Remove %lld targets"), count)
    }

    private func remove(_ targets: [UptimeTarget]) {
        let ids = Set(targets.map(\.id))
        monitor.remove(ids: ids)
        pendingRemoval = []
    }

    private var targetList: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Targets")
                    .font(.caption.bold())
                Spacer()
                if !monitor.targets.isEmpty {
                    Button(
                        monitor.isEditingTargets
                            ? String(localized: "Done") : String(localized: "Edit")
                    ) {
                        monitor.toggleEditing()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .accessibilityLabel(
                        monitor.isEditingTargets
                            ? String(localized: "Finish editing targets")
                            : String(localized: "Edit targets"))
                }
                AppIconButton(systemImage: "plus", label: "Add a target") {
                    monitor.isAddingTarget = true
                }
                .accessibilityLabel("Add an uptime target")
            }
            .padding(.horizontal, DesignToken.Spacing.medium)
            .padding(.top, DesignToken.Spacing.card)

            if let error = monitor.errorMessage {
                ToolkitErrorBanner(message: error)
                    .padding(.horizontal, DesignToken.Spacing.medium)
            }
            if let result = monitor.lastRemovalResult {
                Text(verbatim: result.message)
                    .font(.caption2)
                    .foregroundColor(result.succeeded ? .secondary : AppPalette.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DesignToken.Spacing.medium)
            }

            if monitor.targets.isEmpty {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    Text("Add a website or server to watch.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    AppButton("Add Target", systemImage: "plus", tone: .primary) {
                        monitor.isAddingTarget = true
                    }
                }
                .padding(.horizontal, DesignToken.Spacing.medium)
            } else {
                ScrollView {
                    VStack(spacing: DesignToken.Spacing.hairline) {
                        ForEach(monitor.targets) { target in
                            targetRow(target)
                        }
                    }
                    .padding(.horizontal, DesignToken.Spacing.small)
                }
            }

            Divider()
            if monitor.isEditingTargets {
                HStack(spacing: DesignToken.Spacing.small) {
                    Text(
                        String(
                            format: String(localized: "%lld selected"),
                            monitor.selectedTargetIDs.count)
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        pendingRemoval = monitor.targets.filter {
                            monitor.selectedTargetIDs.contains($0.id)
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .disabled(monitor.selectedTargetIDs.isEmpty)
                }
                .padding(.horizontal, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.medium)
            } else {
                AppButton(
                    "Check All Now", systemImage: "arrow.clockwise", tone: .quiet,
                    isEnabled: !monitor.isChecking && !monitor.targets.isEmpty
                ) {
                    Task { await monitor.checkAllNow() }
                }
                .padding(.horizontal, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.medium)
            }
        }
        .background(Theme.Surface.window)
    }

    private func targetRow(_ target: UptimeTarget) -> some View {
        let state = monitor.state(for: target)
        let condition = monitor.condition(for: target)
        let isMarked = monitor.selectedTargetIDs.contains(target.id)
        let lastTime =
            state.lastCheck?.at.formatted(date: .omitted, time: .shortened) ?? "—"
        return AppListRow(
            statusColor: tone(for: condition).color,
            title: target.name,
            subtitle: target.address,
            trailingText: "\(condition.label) · \(lastTime)",
            isSelected: monitor.isEditingTargets ? isMarked : selectedTarget?.id == target.id,
            isMarked: monitor.isEditingTargets ? isMarked : nil
        ) {
            if monitor.isEditingTargets {
                monitor.toggleSelection(target.id)
            } else {
                monitor.select(target.id)
            }
        }
        .contextMenu {
            Button {
                Task { await monitor.checkNow(target.id) }
            } label: {
                Label("Check Now", systemImage: "arrow.clockwise")
            }
            Button {
                monitor.setEnabled(!target.enabled, for: target)
            } label: {
                Label(
                    target.enabled
                        ? String(localized: "Turn Off") : String(localized: "Turn On"),
                    systemImage: target.enabled ? "pause.circle" : "play.circle")
            }
            Divider()
            Button(role: .destructive) {
                pendingRemoval = [target]
            } label: {
                Label("Remove target", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let target = selectedTarget {
            let state = monitor.state(for: target)
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                    targetHeader(target, state: state)
                    metrics(target, state: state)
                    chartCard(target, state: state)
                    checksTable(state)
                }
                .appContentPadding()
            }
        } else {
            ToolkitEmptyState(
                icon: "clock.badge.checkmark",
                title: "Watch a service",
                message:
                    "Add a website, API or TCP port. Uptime Monitor checks it on a schedule and notifies you when it goes down or comes back."
            )
        }
    }

    private func targetHeader(_ target: UptimeTarget, state: UptimeTargetState) -> some View {
        let condition = monitor.condition(for: target)
        return ResultHeader(
            title: Text(verbatim: target.name),
            subtitle: Text(verbatim: target.address),
            glyph: .symbol(target.kindIcon, tone(for: condition).color),
            details: {
                if let detail = state.lastCheck?.detail {
                    Text(verbatim: detail)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            },
            trailing: {
                VStack(alignment: .trailing, spacing: DesignToken.Spacing.micro) {
                    StatusPill(
                        text: condition.label,
                        tone: tone(for: condition))
                    Toggle(
                        "Enabled",
                        isOn: Binding(
                            get: { target.enabled },
                            set: { monitor.setEnabled($0, for: target) }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                }
            }
        )
    }

    private func metrics(_ target: UptimeTarget, state: UptimeTargetState) -> some View {
        let summary = monitor.periodSummary(for: target)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(
                        title: LocalizedStringKey(summary.uptimeTitle),
                        value: summary.uptimePercent.map { String(format: "%.2f%%", $0) } ?? "—",
                        tint: summary.uptimePercent == nil
                            ? .secondary
                            : (summary.uptimePercent ?? 0) >= 99 ? AppPalette.ok : AppPalette.warning)
                    ToolkitMetric(
                        title: LocalizedStringKey(summary.averageLatencyTitle),
                        value: ToolkitFormat.milliseconds(summary.averageLatencyMilliseconds))
                    ToolkitMetric(
                        title: LocalizedStringKey(summary.outagesTitle),
                        value: summary.outageCount.map(String.init) ?? "—")
                    ToolkitMetric(
                        title: LocalizedStringKey(summary.checksTitle),
                        value: "\(summary.checks.count)")
                    ToolkitMetric(
                        title: "Last check",
                        value: summary.lastCheck?.at.formatted(date: .omitted, time: .shortened)
                            ?? "—")
                    Spacer()
                    AppButton(
                        "Check Now", systemImage: "arrow.clockwise",
                        isEnabled: !monitor.isChecking
                    ) {
                        Task { await monitor.checkNow(state.target.id) }
                    }
                    .fixedSize()
                }
                Text("Uptime, latency, outages and checks use the selected period.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func chartCard(_ target: UptimeTarget, state: UptimeTargetState) -> some View {
        let checks = monitor.periodSummary(for: target).checks
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Latency")
                    Spacer()
                    Picker("Period", selection: $monitor.period) {
                        ForEach(UptimePeriod.allCases) { period in
                            Text(period.title).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }
                if checks.isEmpty {
                    Text("No checks in this period yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DesignToken.Spacing.emptyState)
                } else {
                    Chart {
                        ForEach(checks) { check in
                            if check.isUp, let latency = check.latencyMilliseconds {
                                LineMark(
                                    x: .value("Time", check.at),
                                    y: .value("Latency", latency)
                                )
                                .interpolationMethod(.monotone)
                                PointMark(
                                    x: .value("Time", check.at),
                                    y: .value("Latency", latency)
                                )
                                .symbolSize(18)
                            }
                            if !check.isUp {
                                PointMark(
                                    x: .value("Time", check.at),
                                    y: .value("Latency", 0)
                                )
                                .foregroundStyle(AppPalette.danger)
                                .symbolSize(22)
                            }
                        }
                    }
                    .chartXAxis { chartAxis }
                    .chartYAxis { chartAxis }
                    .chartYAxisLabel("ms", position: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityChartDescriptor(
                        UptimeLatencyDescriptor(checks: checks, targetName: target.name)
                    )
                    .accessibilityLabel("Latency")
                    .accessibilityValue(
                        String(
                            format: String(localized: "%lld checks, %lld down"),
                            checks.count, checks.filter { !$0.isUp }.count)
                    )
                    .frame(height: 190)
                }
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

    private func checksTable(_ state: UptimeTargetState) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Recent checks")
                    Text(
                        String(
                            format: String(localized: "All stored checks: %lld"),
                            state.checks.count)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        pendingRemoval = [state.target]
                    } label: {
                        Label("Remove target", systemImage: "trash")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                if state.checks.isEmpty {
                    Text("Waiting for the first check.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.bottom, DesignToken.Spacing.card)
                } else {
                    AppTable(
                        columns: [
                            AppTableColumn(
                                id: "when", title: "When", minWidth: 120,
                                value: { .number($0.at.timeIntervalSince1970) }
                            ) { check in
                                Text(
                                    check.at.formatted(date: .abbreviated, time: .shortened)
                                )
                                .font(.caption2)
                            },
                            AppTableColumn(
                                id: "status", title: "Status", minWidth: 70,
                                value: { .flag($0.isUp) }
                            ) { check in
                                HStack(spacing: DesignToken.Spacing.tight) {
                                    Circle()
                                        .fill(check.isUp ? AppPalette.ok : AppPalette.danger)
                                        .frame(
                                            width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                                    Text(
                                        check.isUp
                                            ? String(localized: "Up") : String(localized: "Down")
                                    )
                                    .font(.caption)
                                }
                            },
                            AppTableColumn(
                                id: "latency", title: "Latency", minWidth: 80,
                                value: { .number($0.latencyMilliseconds) }
                            ) { check in
                                Text(ToolkitFormat.milliseconds(check.latencyMilliseconds))
                                    .font(.caption.monospacedDigit())
                            },
                            AppTableColumn(
                                id: "detail", title: "Detail", minWidth: 160,
                                value: { .text($0.detail) }
                            ) { check in
                                Text(check.detail ?? "")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            },
                        ],
                        rows: Array(state.checks.suffix(20)), initialKey: "when",
                        ascending: false
                    )
                    .frame(
                        height: ToolkitTableHeight.rows(
                            min(state.checks.count, 20), row: 26, header: 40,
                            minimum: 190, maximum: 280))
                }
            }
        }
    }

    private func tone(for condition: UptimeCondition) -> StatusTone {
        switch condition {
        case .up: return .good
        case .down: return .bad
        case .stale: return .warning
        case .pending, .paused: return .neutral
        }
    }
}

private struct UptimeAddTargetView: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (String, String, UptimeTargetKind, Int) -> Bool

    @State private var name = ""
    @State private var address = ""
    @State private var kind: UptimeTargetKind = .http
    @State private var intervalMinutes = 5
    @State private var errorMessage: String?

    private var placeholder: String {
        switch kind {
        case .http: return "https://example.com/health"
        case .tcp: return "example.com:5432"
        case .tls: return "example.com:443"
        case .dns, .mail: return "example.com"
        }
    }

    private var validationMessage: String {
        switch kind {
        case .http: return String(localized: "Enter a valid HTTP or HTTPS URL.")
        case .tcp: return String(localized: "Enter host:port for the TCP target.")
        case .tls: return String(localized: "Enter host[:port] for the TLS target.")
        case .dns: return String(localized: "Enter a hostname for the DNS target.")
        case .mail: return String(localized: "Enter a domain for the mail target.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
            AppSheetHeader(icon: "plus.circle", title: "Add Target")
            Grid(
                alignment: .leading, horizontalSpacing: DesignToken.Spacing.compact,
                verticalSpacing: DesignToken.Spacing.compact
            ) {
                GridRow {
                    Text("Name").font(.caption).foregroundColor(.secondary)
                    TextField("API Server", text: $name)
                        .textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("Kind").font(.caption).foregroundColor(.secondary)
                    Picker("Kind", selection: $kind) {
                        ForEach(UptimeTargetKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("Address").font(.caption).foregroundColor(.secondary)
                    TextField(placeholder, text: $address)
                        .textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("Every").font(.caption).foregroundColor(.secondary)
                    Picker("Interval", selection: $intervalMinutes) {
                        Text("1 min").tag(1)
                        Text("5 min").tag(5)
                        Text("15 min").tag(15)
                        Text("30 min").tag(30)
                        Text("1 hour").tag(60)
                        Text("6 hours").tag(360)
                        Text("1 day").tag(1_440)
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthComfortable)
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(AppPalette.danger)
            }
            Spacer()
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                Spacer()
                Button("Add") {
                    if onAdd(name, address, kind, intervalMinutes) {
                        dismiss()
                    } else {
                        errorMessage = validationMessage
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact, minHeight: 300)
    }
}

/// VoiceOver audio graph for the uptime latency chart: one continuous series
/// for the latencies of up checks and one discrete series for the down
/// checks, so an outage is audible as a marker instead of a zero latency.
private struct UptimeLatencyDescriptor: AXChartDescriptorRepresentable {
    let checks: [UptimeCheck]
    let targetName: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = checks.latencyChartPoints
        let peak = max(1, points.compactMap(\.latencyMilliseconds).max() ?? 1)
        let start = points.first?.at ?? Date()
        let end = points.last?.at ?? start
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: start
                .timeIntervalSinceReferenceDate...max(
                    end.timeIntervalSinceReferenceDate, start.timeIntervalSinceReferenceDate + 1),
            gridlinePositions: []
        ) { value in
            TimeFormat.clock.string(from: Date(timeIntervalSinceReferenceDate: value))
        }
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Latency",
            range: 0...peak,
            gridlinePositions: []
        ) { value in "\(Int(value.rounded())) milliseconds" }
        let latencyPoints = points.compactMap { point -> AXDataPoint? in
            guard let latency = point.latencyMilliseconds else { return nil }
            return AXDataPoint(
                x: point.at.timeIntervalSinceReferenceDate,
                y: latency,
                label:
                    "\(TimeFormat.clock.string(from: point.at)), \(Int(latency.rounded())) milliseconds"
            )
        }
        let downPoints = points.filter { !$0.isUp }.map { point in
            AXDataPoint(
                x: point.at.timeIntervalSinceReferenceDate,
                y: 0,
                label: "\(TimeFormat.clock.string(from: point.at)), down")
        }
        return AXChartDescriptor(
            title: "Latency",
            summary: String(
                format: String(localized: "%lld checks, %lld down"),
                checks.count, downPoints.count),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: targetName,
                    isContinuous: true,
                    dataPoints: latencyPoints),
                AXDataSeriesDescriptor(
                    name: "Down",
                    isContinuous: false,
                    dataPoints: downPoints),
            ])
    }
}
