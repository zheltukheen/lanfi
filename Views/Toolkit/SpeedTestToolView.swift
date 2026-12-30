import Foundation
import SwiftUI

private enum SpeedTestTab: String {
    case result, history
}

struct SpeedTestToolView: View {
    @ObservedObject var model: SpeedTestToolModel
    @ObservedObject var toolkit: ToolkitViewModel
    private var tab: SpeedTestTab {
        get { toolkit.currentSubroute == SpeedTestTab.history.rawValue ? .history : .result }
        nonmutating set { toolkit.select(.speedTest, subroute: newValue == .history ? newValue.rawValue : nil) }
    }
    @State private var showingClearHistory = false

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: [
                        .init(id: SpeedTestTab.result.rawValue, title: "Result", icon: "speedometer"),
                        .init(id: SpeedTestTab.history.rawValue, title: "History", icon: "clock.arrow.circlepath"),
                    ],
                    selection: Binding(
                        get: { tab.rawValue },
                        set: { tab = SpeedTestTab(rawValue: $0) ?? tab }))
            } trailing: {
                if tab == .result || model.isRunning {
                    StatusPill(text: statusText, tone: statusTone)
                } else {
                    AppButton("Run Test", tone: .primary) {
                        tab = .result
                        model.run()
                    }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.card) {
                    if tab == .result || model.isRunning { controls }
                    if model.isRunning {
                        ToolkitStatusLine(
                            text: String(localized: "Testing…"),
                            tone: .running,
                            isRunning: true,
                            detail: String(
                                localized:
                                    "networkQuality measures download, upload, latency and responsiveness in one pass of up to 20 seconds."
                            ))
                    }
                    if tab == .result, let error = model.errorMessage {
                        ToolkitErrorBanner(message: error)
                    }
                    if tab == .history, let historyMessage = model.historyMessage {
                        ToolkitErrorBanner(message: historyMessage)
                    }
                    if tab == .history, let historyNotice = model.historyNotice {
                        HStack(spacing: DesignToken.Spacing.tight) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(AppPalette.ok)
                            Text(historyNotice)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    switch tab {
                    case .result:
                        resultSection
                    case .history:
                        historySection
                    }
                }
                .appContentPadding()
            }
        }
        .confirmationDialog(
            "Clear speed-test history?",
            isPresented: $showingClearHistory,
            titleVisibility: .visible
        ) {
            Button("Clear history", role: .destructive) {
                model.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                String(
                    format: String(
                        localized:
                            "%lld saved speed tests will be deleted, including the per-network averages and deltas."
                    ),
                    model.history.count)
            )
        }
    }

    // MARK: - Controls

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.compact) {
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text("Apple networkQuality")
                        .font(Theme.Typography.cardTitle)
                    Text("No third-party service; results stay on this Mac.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Picker("Schedule", selection: $model.schedule) {
                        ForEach(SpeedTestSchedule.allCases) { schedule in
                            Text(schedule.title).tag(schedule)
                        }
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthComfortable)
                    Text(model.scheduleSummary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(nextRunText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if model.isRunning {
                    AppButton("Stop", systemImage: "stop.fill", tone: .secondary) {
                        model.cancel()
                    }
                } else {
                    AppButton("Run Test", tone: .primary) {
                        tab = .result
                        model.run()
                    }
                }
                if tab == .result {
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.isRunning || (model.report == nil && model.errorMessage == nil))
                }
            }
        }
    }

    private var nextRunText: String {
        guard model.schedule != .off, let nextRun = model.nextRun else {
            return String(localized: "Next run: not scheduled")
        }
        return String(
            format: String(localized: "Next run: %@"),
            nextRun.formatted(date: .abbreviated, time: .shortened))
    }

    private var statusText: String {
        if model.isRunning { return String(localized: "Testing…") }
        if model.errorMessage != nil { return String(localized: "Failed") }
        guard let report = model.report else { return String(localized: "Ready") }
        return report.testedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        if model.errorMessage != nil { return .bad }
        return model.report == nil ? .neutral : .good
    }

    // MARK: - Result

    @ViewBuilder private var resultSection: some View {
        if let report = model.report {
            if let context = model.resultContext() {
                resultContextCard(context, report: report)
            }
            metrics(report)
            if report.uploadMbps == nil {
                Text("Upload was not measured in this result.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let grade = report.bufferbloatGrade {
                gradeCard(report, grade: grade)
            }
        } else if !model.isRunning && model.errorMessage == nil {
            ToolkitEmptyState(
                icon: "speedometer",
                title: "Measure the line",
                message:
                    "Download, upload, latency and responsiveness from Apple's networkQuality. It uses real test traffic for up to 20 seconds."
            )
        }
    }

    /// The shown result always states its network/AP, date and age. While a
    /// new test runs the kept report is marked as the previous result.
    private func resultContextCard(_ context: SpeedTestResultContext, report: ThroughputReport)
        -> some View
    {
        AppCard(padding: DesignToken.Spacing.medium) {
            HStack(spacing: DesignToken.Spacing.small) {
                StatusPill(text: sourceText(context.source), tone: sourceTone(context.source))
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(context.networkLabel)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    Text(context.apDetail ?? String(localized: "Not recorded"))
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                    Text(context.testedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(relativeAge(context.testedAt))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                if let group = historyGroups.first(where: { $0.latest?.report == report }) {
                    AppButton("History", systemImage: "clock.arrow.circlepath", tone: .quiet) {
                        model.selectHistoryNetwork(group.id)
                        tab = .history
                    }
                }
            }
        }
    }

    private func sourceText(_ source: SpeedTestResultSource) -> String {
        switch source {
        case .current: return String(localized: "Result")
        case .saved: return String(localized: "Saved result")
        case .previous: return String(localized: "Previous result")
        }
    }

    private func sourceTone(_ source: SpeedTestResultSource) -> StatusTone {
        switch source {
        case .current: return .good
        case .saved: return .info
        case .previous: return .neutral
        }
    }

    private func relativeAge(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func metrics(_ report: ThroughputReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 130), spacing: DesignToken.Spacing.large)],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.medium
                ) {
                    ToolkitMetric(
                        title: "Download",
                        value: ToolkitFormat.megabitsPerSecond(report.downloadMbps))
                    ToolkitMetric(
                        title: "Upload",
                        value: ToolkitFormat.megabitsPerSecond(report.uploadMbps))
                    ToolkitMetric(
                        title: "Idle latency",
                        value: ToolkitFormat.milliseconds(report.latencyMilliseconds))
                    ToolkitMetric(
                        title: "Responsiveness",
                        value: ToolkitFormat.roundTripsPerMinute(report.responsiveness))
                }
                Text("Idle latency (ms): round trip with no other traffic.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text("Responsiveness (RPM): round trips per minute while the line is busy.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func gradeCard(_ report: ThroughputReport, grade: String) -> some View {
        ResultHeader(
            title: Text(
                verbatim: String(
                    format: String(localized: "Bufferbloat %@"),
                    report.bufferbloatLabel ?? grade)),
            glyph: .score(grade, gradeColor(grade)),
            details: {
                Text(
                    "Responsiveness measures round trips per minute while the line is saturated. A low grade means latency spikes when something is downloading."
                )
                .font(.caption)
                .foregroundColor(.secondary)
            },
            trailing: { EmptyView() }
        )
    }

    // MARK: - History

    private var historyGroups: [SpeedTestNetworkHistory] {
        model.networkGroups
    }

    private var visibleHistory: [ThroughputMeasurement] {
        model.measurements(forNetwork: model.effectiveHistoryNetworkKey)
    }

    private var selectedGroup: SpeedTestNetworkHistory? {
        guard let key = model.effectiveHistoryNetworkKey else { return nil }
        return historyGroups.first { $0.id == key }
    }

    private var historySection: some View {
        VStack(spacing: DesignToken.Spacing.medium) {
            if model.unreadHistoryCount > 0 {
                Text(
                    String(
                        format: String(localized: "%lld saved history entries could not be read."),
                        model.unreadHistoryCount)
                )
                .font(.caption)
                .foregroundColor(.secondary)
            }
            if !historyGroups.isEmpty {
                networkPicker
            }
            if let selectedGroup {
                networkSummary(selectedGroup)
            }
            historyCard
        }
    }

    private var networkPicker: some View {
        AppCard(padding: DesignToken.Spacing.medium) {
            HStack(spacing: DesignToken.Spacing.small) {
                SectionLabel("Network")
                Picker(
                    "Network",
                    selection: Binding(
                        get: { model.effectiveHistoryNetworkKey },
                        set: { model.selectHistoryNetwork($0) })
                ) {
                    Text("All networks").tag(String?.none)
                    ForEach(historyGroups) { group in
                        Text("\(group.network.displayName) (\(group.testCount))")
                            .tag(Optional(group.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
                Spacer()
                Text("Speed tests are grouped by the SSID that was connected when they ran.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func networkSummary(_ group: SpeedTestNetworkHistory) -> some View {
        let summary = SpeedTestHistorySummary(group: group)
        return AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "wifi")
                        .foregroundColor(AppPalette.band(.band5))
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text(group.network.displayName)
                            .lineLimit(1).truncationMode(.middle)
                            .font(Theme.Typography.cardTitle)
                        Text(group.network.connectionDetail ?? String(localized: "Not recorded"))
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(String(format: String(localized: "%lld tests"), group.testCount))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    if let grade = summary.grade {
                        StatusPill(text: "Bufferbloat \(grade)", tone: gradeTone(grade))
                    }
                }
                Text(periodText(summary))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 140), spacing: DesignToken.Spacing.large)],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.medium
                ) {
                    summaryMetric(
                        title: "Latest down",
                        value: summary.latest?.downloadMbps,
                        unit: "Mbps",
                        delta: summary.downloadDeltaMbps,
                        higherIsBetter: true)
                    summaryMetric(
                        title: "Latest up",
                        value: summary.latest?.uploadMbps,
                        unit: "Mbps",
                        delta: summary.uploadDeltaMbps,
                        higherIsBetter: true)
                    summaryMetric(
                        title: "Latest latency",
                        value: summary.latest?.latencyMilliseconds,
                        unit: "ms",
                        delta: summary.latencyDeltaMilliseconds,
                        higherIsBetter: false)
                    ToolkitMetric(
                        title: "Average down",
                        value: ToolkitFormat.megabitsPerSecond(summary.averageDownloadMbps))
                    ToolkitMetric(
                        title: "Average up",
                        value: ToolkitFormat.megabitsPerSecond(summary.averageUploadMbps))
                    ToolkitMetric(
                        title: "Average latency",
                        value: ToolkitFormat.milliseconds(summary.averageLatencyMilliseconds))
                }
                if summary.hasPrevious {
                    Text("Deltas compare the latest test with the previous test on this network.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func periodText(_ summary: SpeedTestHistorySummary) -> String {
        guard let start = summary.periodStart, let end = summary.periodEnd else {
            return String(localized: "Period: not recorded")
        }
        let startText = start.formatted(date: .abbreviated, time: .omitted)
        let endText = end.formatted(date: .abbreviated, time: .omitted)
        if startText == endText {
            return String(format: String(localized: "Period: %@"), startText)
        }
        return String(format: String(localized: "Period: %@ – %@"), startText, endText)
    }

    private func summaryMetric(
        title: LocalizedStringKey, value: Double?, unit: String, delta: Double?,
        higherIsBetter: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(value.map { String(format: "%.0f %@", $0, unit) } ?? "—")
                .font(DesignToken.Typography.metric)
                .monospacedDigit()
            HStack(spacing: DesignToken.Spacing.tight) {
                Text(title)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if let delta, abs(delta) >= 0.5 {
                    Text(String(format: "%+.0f", delta))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundColor(
                            deltaIsGood(delta, higherIsBetter: higherIsBetter)
                                ? AppPalette.ok : AppPalette.danger)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func deltaIsGood(_ delta: Double, higherIsBetter: Bool) -> Bool {
        higherIsBetter ? delta > 0 : delta < 0
    }

    private func gradeTone(_ grade: String) -> StatusTone {
        switch grade {
        case "A", "B": return .good
        case "C": return .warning
        default: return .bad
        }
    }

    private var historyCard: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("History")
                    Spacer()
                    AppButton("Clear history", tone: .quiet) { showingClearHistory = true }
                        .font(.caption2)
                        .disabled(model.history.isEmpty || model.isRunning)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                if visibleHistory.isEmpty {
                    Text(
                        model.effectiveHistoryNetworkKey == nil
                            ? "Scheduled and manual tests land here."
                            : "No tests recorded on this network yet."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, DesignToken.Spacing.card)
                    .padding(.bottom, DesignToken.Spacing.card)
                } else {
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
                                id: "network", title: "Network", minWidth: 120,
                                value: {
                                    .text(
                                        $0.network?.displayName
                                            ?? String(localized: "Not recorded"))
                                }
                            ) { measurement in
                                Text(
                                    measurement.network?.displayName
                                        ?? String(localized: "Not recorded")
                                )
                                .font(.caption2)
                                .lineLimit(1)
                            },
                            AppTableColumn(
                                id: "accessPoint", title: "Access point", minWidth: 150,
                                value: {
                                    .text(
                                        $0.network?.connectionDetail
                                            ?? String(localized: "Not recorded"))
                                }
                            ) { measurement in
                                Text(
                                    measurement.network?.connectionDetail
                                        ?? String(localized: "Not recorded")
                                )
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            },
                            AppTableColumn(
                                id: "down", title: "Download", minWidth: 90,
                                value: { .number($0.report.downloadMbps) }
                            ) { measurement in
                                Text(
                                    ToolkitFormat.megabitsPerSecond(measurement.report.downloadMbps)
                                )
                                .font(.caption.monospacedDigit())
                            },
                            AppTableColumn(
                                id: "up", title: "Upload", minWidth: 90,
                                value: { .number($0.report.uploadMbps) }
                            ) { measurement in
                                Text(
                                    ToolkitFormat.megabitsPerSecond(measurement.report.uploadMbps)
                                )
                                .font(.caption.monospacedDigit())
                            },
                            AppTableColumn(
                                id: "latency", title: "Latency", minWidth: 80,
                                value: { .number($0.report.latencyMilliseconds) }
                            ) { measurement in
                                Text(
                                    ToolkitFormat.milliseconds(measurement.report.latencyMilliseconds)
                                )
                                .font(.caption.monospacedDigit())
                            },
                            AppTableColumn(
                                id: "grade", title: "Grade", minWidth: 60,
                                value: { .text($0.bufferbloatGrade) }
                            ) { measurement in
                                Text(measurement.bufferbloatGrade ?? "—")
                                    .font(.caption.bold())
                            },
                        ],
                        rows: visibleHistory, initialKey: "when", ascending: false
                    )
                    .frame(height: min(CGFloat(visibleHistory.count) * 24 + 46, 240))
                }
            }
        }
    }

    private func gradeColor(_ grade: String?) -> Color {
        switch grade {
        case "A", "B": return AppPalette.ok
        case "C": return AppPalette.warning
        case "D", "F": return AppPalette.danger
        default: return .secondary
        }
    }
}
