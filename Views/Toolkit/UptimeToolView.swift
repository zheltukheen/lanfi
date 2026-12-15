import Accessibility
import Charts
import SwiftUI
import LanFiCore

struct UptimeToolView: View {
    @ObservedObject var monitor: UptimeMonitor
    @State private var selectedID: UUID?
    @State private var showingAdd = false
    @State private var period: UptimePeriod = .day
    @State private var isEditing = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var pendingRemoval: [UptimeTarget] = []

    private var selectedTarget: UptimeTarget? {
        if let selectedID, let target = monitor.targets.first(where: { $0.id == selectedID }) {
            return target
        }
        return monitor.targets.first
    }

    var body: some View {
        HStack(spacing: 0) {
            targetList
                .frame(width: 250)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showingAdd) {
            UptimeAddTargetView { name, address, kind, interval in
                monitor.add(name: name, address: address, kind: kind, intervalMinutes: interval)
            }
        }
        .onAppear {
            if selectedID == nil { selectedID = monitor.targets.first?.id }
        }
        .onChange(of: monitor.targets) { targets in
            let ids = Set(targets.map(\.id))
            selectedIDs.formIntersection(ids)
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = targets.first?.id
            }
            if targets.isEmpty { isEditing = false }
        }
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
        selectedIDs.subtract(ids)
        if let selectedID, ids.contains(selectedID) {
            self.selectedID = monitor.targets.first?.id
        }
        pendingRemoval = []
        if monitor.targets.isEmpty { isEditing = false }
    }

    private func toggleEditing() {
        isEditing.toggle()
        selectedIDs.removeAll()
    }

    private func toggleSelection(_ target: UptimeTarget) {
        if selectedIDs.contains(target.id) {
            selectedIDs.remove(target.id)
        } else {
            selectedIDs.insert(target.id)
        }
    }

    private var targetList: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Targets")
                    .font(.caption.bold())
                Spacer()
                if !monitor.targets.isEmpty {
                    Button(isEditing ? String(localized: "Done") : String(localized: "Edit")) {
                        toggleEditing()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .accessibilityLabel(
                        isEditing
                            ? String(localized: "Finish editing targets")
                            : String(localized: "Edit targets"))
                }
                AppIconButton(systemImage: "plus", label: "Add a target") {
                    showingAdd = true
                }
                .accessibilityLabel("Add an uptime target")
            }
            .padding(.horizontal, DesignToken.Spacing.medium)
            .padding(.top, DesignToken.Spacing.card)

            if monitor.targets.isEmpty {
                Text("Add a website or server to watch.")
                    .font(.caption)
                    .foregroundColor(.secondary)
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
            if isEditing {
                HStack(spacing: DesignToken.Spacing.small) {
                    Text(
                        String(
                            format: String(localized: "%lld selected"), selectedIDs.count)
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    Spacer()
                    Button(role: .destructive) {
                        pendingRemoval = monitor.targets.filter {
                            selectedIDs.contains($0.id)
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .disabled(selectedIDs.isEmpty)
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
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func targetRow(_ target: UptimeTarget) -> some View {
        let state = monitor.state(for: target)
        let isMarked = selectedIDs.contains(target.id)
        return AppListRow(
            statusColor: tone(for: state.isUp).color,
            title: target.name,
            subtitle: target.address,
            trailingText: state.uptimePercent.map { String(format: "%.1f%%", $0) },
            isSelected: isEditing ? isMarked : selectedTarget?.id == target.id,
            isMarked: isEditing ? isMarked : nil
        ) {
            if isEditing {
                toggleSelection(target)
            } else {
                selectedID = target.id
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
                    metrics(state)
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
        ResultHeader(
            title: Text(verbatim: target.name),
            subtitle: Text(verbatim: target.address),
            glyph: .symbol(target.kindIcon, tone(for: state.isUp).color),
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
                        text: state.isUp.map { $0 ? String(localized: "Up") : String(localized: "Down") }
                            ?? String(localized: "No checks"),
                        tone: tone(for: state.isUp))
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

    private func metrics(_ state: UptimeTargetState) -> some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.sheet) {
                ToolkitMetric(
                    title: "Uptime",
                    value: state.uptimePercent.map { String(format: "%.2f%%", $0) } ?? "—",
                    tint: (state.uptimePercent ?? 100) >= 99 ? AppPalette.ok : AppPalette.warning)
                ToolkitMetric(
                    title: "Average latency",
                    value: ToolkitFormat.milliseconds(state.averageLatencyMilliseconds))
                ToolkitMetric(title: "Outages", value: "\(state.outageCount)")
                ToolkitMetric(title: "Checks", value: "\(state.checks.count)")
                ToolkitMetric(
                    title: "Last check",
                    value: state.lastCheck?.at.formatted(date: .omitted, time: .shortened)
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
        }
    }

    private func chartCard(_ target: UptimeTarget, state: UptimeTargetState) -> some View {
        let cutoff = Date().addingTimeInterval(-period.seconds)
        let checks = state.checks.filter { $0.at >= cutoff }
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Latency")
                    Spacer()
                    Picker("Period", selection: $period) {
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
                    Spacer()
                    Button(role: .destructive) {
                        monitor.remove(state.target)
                        selectedID = nil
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

    private func tone(for isUp: Bool?) -> StatusTone {
        guard let isUp else { return .neutral }
        return isUp ? .good : .bad
    }
}

enum UptimePeriod: String, CaseIterable, Identifiable {
    case day
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return String(localized: "Day")
        case .week: return String(localized: "Week")
        case .month: return String(localized: "Month")
        }
    }

    var seconds: TimeInterval {
        switch self {
        case .day: return 24 * 60 * 60
        case .week: return 7 * 24 * 60 * 60
        case .month: return 30 * 24 * 60 * 60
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
