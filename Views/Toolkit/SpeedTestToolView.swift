import SwiftUI

private enum SpeedTestTab: String {
    case result, history
}

struct SpeedTestToolView: View {
    @ObservedObject var model: SpeedTestToolModel
    @ObservedObject var toolkit: ToolkitViewModel
    @State private var tab: SpeedTestTab = .result
    @State private var historyNetworkKey: String?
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
                StatusPill(text: statusText, tone: statusTone)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.card) {
                    controls
                    if let error = model.errorMessage {
                        ToolkitErrorBanner(message: error)
                    }
                    if let historyMessage = model.historyMessage {
                        ToolkitErrorBanner(message: historyMessage)
                    }
                    switch tab {
                    case .result:
                        if let report = model.report {
                            if model.isRunning {
                                Text(
                                    String(
                                        format: String(localized: "Previous result · %@"),
                                        report.testedAt.formatted(
                                            date: .abbreviated, time: .shortened))
                                )
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                            metrics(report)
                            if let group = historyGroups.first(where: { $0.latest?.report == report }) {
                                networkSummary(group, showsLatest: false)
                            }
                            if report.bufferbloatGrade != nil { gradeCard(report) }
                        } else if !model.isRunning && model.errorMessage == nil {
                            ToolkitEmptyState(
                                icon: "speedometer",
                                title: "Measure the line",
                                message:
                                    "Download, upload, latency and responsiveness from Apple's networkQuality. It uses real test traffic for up to 20 seconds."
                            )
                        }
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
                historyNetworkKey = nil
                model.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every saved speed test is deleted, including the per-network averages and deltas.")
        }
        .onAppear {
            if toolkit.currentSubroute == SpeedTestTab.history.rawValue {
                tab = .history
            }
        }
        .onChange(of: tab) { newTab in
            toolkit.setSubroute(newTab == .history ? SpeedTestTab.history.rawValue : nil)
        }
    }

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
                    if model.schedule != .off {
                        Text(nextRunText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                AppButton("Run Test", tone: .primary, isBusy: model.isRunning) {
                    tab = .result
                    model.run()
                }
                if model.isRunning {
                    AppButton("Cancel", tone: .secondary) { model.cancel() }
                }
                if tab == .result {
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.isRunning || (model.report == nil && model.errorMessage == nil))
                }
            }
        }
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

    private func metrics(_ report: ThroughputReport) -> some View {
        ToolkitCard {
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
        }
    }

    private func gradeCard(_ report: ThroughputReport) -> some View {
        ResultHeader(
            title: Text(
                verbatim: String(
                    format: String(localized: "Bufferbloat %@"),
                    report.bufferbloatLabel ?? "—")),
            glyph: .score(report.bufferbloatGrade ?? "—", gradeColor(report.bufferbloatGrade)),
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

    private var nextRunText: String {
        guard let nextRun = model.nextRun else {
            return String(localized: "Runs at the next check")
        }
        return nextRun.formatted(date: .abbreviated, time: .shortened)
    }

    private var historyGroups: [SpeedTestNetworkHistory] {
        model.networkGroups
    }

    private var visibleHistory: [ThroughputMeasurement] {
        model.measurements(forNetwork: historyNetworkKey)
    }

    private var selectedGroup: SpeedTestNetworkHistory? {
        guard let historyNetworkKey else { return nil }
        return historyGroups.first { $0.id == historyNetworkKey }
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
                Picker("Network", selection: $historyNetworkKey) {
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

    private func networkSummary(_ group: SpeedTestNetworkHistory, showsLatest: Bool = true) -> some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "wifi")
                        .foregroundColor(AppPalette.band(.band5))
                    Text(group.network.displayName)
                        .lineLimit(1).truncationMode(.middle)
                        .font(Theme.Typography.cardTitle)
                    if let bssid = group.latest?.network?.bssid {
                        Text(bssid)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Text(String(format: String(localized: "%lld tests"), group.testCount))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    if !showsLatest {
                        AppButton("History", systemImage: "clock.arrow.circlepath", tone: .quiet) {
                            historyNetworkKey = group.id
                            tab = .history
                        }
                    } else if let grade = group.latest?.bufferbloatGrade {
                        StatusPill(text: "Bufferbloat \(grade)", tone: gradeTone(grade))
                    }
                }
                if showsLatest {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140), spacing: DesignToken.Spacing.large)],
                        alignment: .leading,
                        spacing: DesignToken.Spacing.medium
                    ) {
                        summaryMetric(
                            title: "Latest down",
                            value: group.latest?.report.downloadMbps,
                            unit: "Mbps",
                            delta: group.downloadDeltaMbps,
                            higherIsBetter: true)
                        summaryMetric(
                            title: "Latest up",
                            value: group.latest?.report.uploadMbps,
                            unit: "Mbps",
                            delta: group.uploadDeltaMbps,
                            higherIsBetter: true)
                        summaryMetric(
                            title: "Latency",
                            value: group.latest?.report.latencyMilliseconds,
                            unit: "ms",
                            delta: group.latencyDeltaMilliseconds,
                            higherIsBetter: false)
                        ToolkitMetric(
                            title: "Average down",
                            value: ToolkitFormat.megabitsPerSecond(group.averageDownloadMbps))
                    }
                }
                if let delta = group.downloadDeltaMbps {
                    Text(
                        String(
                            format: String(
                                localized:
                                    "Compared with the previous test on this network: %+.0f Mbps down."
                            ),
                            delta)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
        }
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
                        historyNetworkKey == nil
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
