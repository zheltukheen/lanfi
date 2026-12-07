import AppKit
import Charts
import LanFiCore
import SwiftUI
import UniformTypeIdentifiers

/// Rolling view of the connected Wi-Fi link. Samples are intentionally
/// separated from the scan table: the table answers "what is around me now",
/// this view answers "what happened over the last hours".
struct MonitorView: View {
    @ObservedObject var monitor: MonitorViewModel
    @ObservedObject var gateway: GatewayLatencyMonitor
    @ObservedObject private var problems = ProblemRecordService.shared
    @EnvironmentObject private var toolkit: ToolkitViewModel
    @State private var showingClear = false
    @State private var showingAlerts = false
    @State private var comparisonWindow: ComparisonWindow = .hour
    /// G20: all networks by default, so the card keeps its old meaning.
    @State private var reliabilityScope: ReliabilityScope = .allNetworks
    @State private var exportError: String?

    private enum ComparisonWindow: String, CaseIterable, Identifiable {
        case hour
        case sixHours
        case day

        var id: String { rawValue }

        var title: String {
            switch self {
            case .hour: return "1 h"
            case .sixHours: return "6 h"
            case .day: return "24 h"
            }
        }

        var interval: TimeInterval {
            switch self {
            case .hour: return 60 * 60
            case .sixHours: return 6 * 60 * 60
            case .day: return 24 * 60 * 60
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if monitor.samples.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                        currentLink
                        statisticsRow
                        reliabilityCard
                        gatewayLatencyCard
                        problemHistoryCard
                        comparisonRow
                        chart
                        peerList
                        events
                        Text(
                            "Sampling every \(Int(monitor.retention.sampleInterval)) s · stored locally in Application Support"
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                    .padding(DesignToken.Spacing.medium)
                }
            }
        }
        .sheet(isPresented: $showingAlerts) {
            MonitorAlertSettingsView(monitor: monitor)
        }
        .alert("Clear monitor history?", isPresented: $showingClear) {
            Button("Clear", role: .destructive) { monitor.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every sample and event. It cannot be undone.")
        }
        .alert(
            "Could not export",
            isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: DesignToken.Spacing.medium) {
            Label("Wi-Fi Monitor", systemImage: "waveform.path.ecg.rectangle")
                .font(Theme.Typography.cardTitle)

            Toggle("Record", isOn: $monitor.isRecording)
                .toggleStyle(.switch)
                .controlSize(.small)

            Picker("Keep", selection: $monitor.retention) {
                ForEach(MonitorRetention.allCases) { retention in
                    Text(retention.title).tag(retention)
                }
            }
            .labelsHidden()
            .frame(width: DesignToken.Layout.controlWidthMedium)

            Spacer()

            if let last = monitor.lastSample {
                Text("\(last.rssi) dBm")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            Button {
                showingAlerts = true
            } label: {
                Image(systemName: monitor.alerts.anyEnabled ? "bell.badge" : "bell")
            }
            .help("Monitor alerts")
            .accessibilityLabel("Monitor alerts")
            Menu {
                Button("Connected samples…") { exportCSV(peers: false) }
                Button("Visible networks…") { exportCSV(peers: true) }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .appMenuStyle()
            .disabled(monitor.samples.isEmpty && monitor.peers.isEmpty)
            Button("Clear") { showingClear = true }
                .disabled(monitor.samples.isEmpty)
        }
        .padding(.horizontal, DesignToken.Spacing.medium)
        .padding(.vertical, DesignToken.Spacing.small)
    }

    private var emptyState: some View {
        AppEmptyState(
            icon: "waveform.path.ecg.rectangle",
            title: Text("No samples yet"),
            message: Text(
                "Turn on Record and keep LanFi running. The connected link is sampled once per \(Int(monitor.retention.sampleInterval)) seconds, with roaming, channel and security events."
            )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var currentLink: some View {
        if let last = monitor.lastSample {
            ResultHeader(
                title: Text(
                    verbatim: last.ssid.isEmpty ? String(localized: "Hidden network") : last.ssid),
                subtitle: Text(
                    verbatim:
                        "\(last.bssid) · \(last.band) · channel \(last.channel) · \(last.security)"),
                showsCard: false,
                trailing: {
                    Text("\(last.rssi) dBm")
                        .font(.title2.monospacedDigit().bold())
                        .foregroundColor(color(for: last.rssi))
                }
            )
        }
    }

    @ViewBuilder
    private var statisticsRow: some View {
        if let stats = monitor.statistics {
            HStack(spacing: DesignToken.Layout.contentPadding) {
                statistic("Min", value: "\(stats.minimum) dBm")
                statistic("Avg", value: "\(stats.averageRounded) dBm")
                statistic("Max", value: "\(stats.maximum) dBm")
                statistic("p95", value: "\(stats.p95) dBm")
                statistic("Samples", value: "\(stats.count)")
                Spacer()
            }
            .padding(DesignToken.Spacing.compact)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
        }
    }

    /// G10: a verdict over the recorded window instead of a timeline the reader
    /// has to interpret themselves.
    private var reliabilityCard: some View {
        let scoped = monitor.reliability(for: resolvedReliabilityScope)
        let assessment = scoped.assessment
        return VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack(spacing: DesignToken.Spacing.small) {
                Text("Reliability").font(Theme.Typography.cardTitle)
                Picker("Network", selection: $reliabilityScope) {
                    Text("All networks").tag(ReliabilityScope.allNetworks)
                    ForEach(monitor.reliabilityScopes) { scope in
                        Text(scope.ssid).tag(ReliabilityScope.network(ssid: scope.ssid))
                    }
                }
                .labelsHidden()
                .frame(width: DesignToken.Layout.controlWidthWide)
                .disabled(monitor.reliabilityScopes.count < 2)
                Spacer()
                AppBadge(
                    text: assessment.grade.title,
                    color: color(for: assessment.grade),
                    style: .pill)
            }

            if let score = assessment.score {
                HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                    Text("\(score)")
                        .font(DesignToken.Typography.displayNumber)
                        .foregroundColor(color(for: assessment.grade))
                    Text("out of 100")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(observationLabel(assessment))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                if assessment.unobservedSeconds >= 60 {
                    Text(
                        String(
                            format: String(
                                localized:
                                    "Not observed for %@ — LanFi was closed or the Mac slept."
                            ), durationText(assessment.unobservedSeconds))
                    )
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                }
                if assessment.weakSampleShare > 0 {
                    Text(
                        String(
                            format: String(localized: "Weak signal for %lld%% of samples"),
                            Int((assessment.weakSampleShare * 100).rounded()))
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                if assessment.problems.isEmpty {
                    Text("No disconnects, failed roams or weak stretches in this window.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(assessment.problems.prefix(6)) { problem in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundColor(AppPalette.warning)
                            Text(problem.signal.title)
                                .font(.caption)
                            Spacer()
                            Text(problemRange(problem))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                            Text("×\(problem.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                            if scoped.recurring.contains(problem.signal) {
                                Text(
                                    String(
                                        format: String(localized: "Recurring · %lld days"),
                                        scoped.days(for: problem.signal))
                                )
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(AppPalette.warning)
                            }
                        }
                    }
                }
            } else {
                Text("Not enough data yet")
                    .font(.caption.weight(.semibold))
                Text(
                    String(
                        format: String(
                            localized:
                                "A verdict needs at least %lld samples over %@; this window has %lld."
                        ), ReliabilityAssessor.minimumSamples,
                        durationText(ReliabilityAssessor.minimumObservation), assessment.sampleCount)
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if assessment.coverage < ReliabilityAssessor.minimumCoverage,
                    assessment.unobservedSeconds >= 60
                {
                    Text(
                        String(
                            format: String(
                                localized:
                                    "Only %lld%% of this window was observed; a verdict needs more continuous recording."
                            ), Int((assessment.coverage * 100).rounded()))
                    )
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
        .onChange(of: monitor.samples.count) { _ in
            if case .network(let ssid) = reliabilityScope,
                !monitor.reliabilityScopes.contains(where: { $0.ssid == ssid })
            {
                reliabilityScope = .allNetworks
            }
        }
    }

    /// A network that vanished from the history falls back to all networks
    /// instead of showing an empty card.
    private var resolvedReliabilityScope: ReliabilityScope {
        switch reliabilityScope {
        case .allNetworks:
            return .allNetworks
        case .network(let ssid):
            let known = monitor.reliabilityScopes.contains { $0.ssid == ssid }
            return known ? reliabilityScope : .allNetworks
        }
    }

    /// G22: problems that crossed the threshold, with the ids of the evidence
    /// behind them and what happened in the six hours after the last sighting.
    private var problemHistoryCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Problem history").font(Theme.Typography.cardTitle)
            if problems.records.isEmpty {
                Text("No problems recorded yet.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                ForEach(problems.records.prefix(5)) { record in
                    problemRow(record)
                }
            }
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private func problemRow(_ record: ProblemRecord) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            HStack(spacing: DesignToken.Spacing.small) {
                Text(record.signal.title)
                    .font(.caption.weight(.semibold))
                Text(record.ssid)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Text("×\(record.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                Button("Check next") {
                    switch record.suggestedCheck {
                    case .diagnostics: toolkit.select(.internetCheck)
                    case .toolkit: toolkit.select(.wifiAnalyzer)
                    }
                }
                .controlSize(.small)
            }
            Text(
                String(
                    format: String(localized: "%lld samples · %lld events"),
                    record.sampleIDs.count, record.eventIDs.count)
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            if record.diagnosticReportID != nil {
                Text("Diagnostics report recorded")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let followUp = problems.followUp(for: record, snapshot: monitor.snapshot) {
                Text(
                    String(
                        format: String(localized: "Follow-up: %lld samples, %lld events"),
                        followUp.sampleCount, followUp.additionalEvents)
                        + (followUp.isComplete ? "" : " …")
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            } else {
                Text("Follow-up pending")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, DesignToken.Spacing.hairline)
    }

    /// G21: the latest gateway round-trip against this network's saved
    /// reference, with the reference's own age and sample count.
    private var gatewayLatencyCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Gateway latency").font(Theme.Typography.cardTitle)
                Spacer()
                AppBadge(
                    text: gatewayVerdictTitle,
                    color: gatewayVerdictColor,
                    style: .pill)
            }

            if let sample = gateway.latest {
                HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                    Text("\(Int(sample.milliseconds.rounded())) ms")
                        .font(DesignToken.Typography.displayNumber)
                        .foregroundColor(.primary)
                    Text("\(sample.gateway) · \(sample.interface)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                    Spacer()
                }
            }

            switch gateway.verdict {
            case .noReference(let needed):
                Text(
                    String(
                        format: String(
                            localized:
                                "A reference needs %lld readings on this network; the comparison appears once they are recorded."
                        ), needed)
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            case .stale(let reference):
                Text(
                    String(
                        format: String(
                            localized:
                                "The reference is %@ old; a newer reading starts a new one."),
                        durationText(Date().timeIntervalSince(reference.latest)))
                )
                .font(.caption2)
                .foregroundColor(AppPalette.warning)
                .fixedSize(horizontal: false, vertical: true)
            case .within(let reference), .outside(let reference):
                Text(
                    String(
                        format: String(
                            localized: "Reference %@–%@ ms · %lld readings · %@ old"),
                        "\(Int(reference.lowerBound.rounded()))",
                        "\(Int(reference.upperBound.rounded()))",
                        reference.sampleCount,
                        durationText(Date().timeIntervalSince(reference.latest)))
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Text("A reading inside the reference is not a general network-health verdict.")
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private var gatewayVerdictTitle: String {
        switch gateway.verdict {
        case .noReference: return String(localized: "No reference yet")
        case .stale: return String(localized: "Stale reference")
        case .within: return String(localized: "Within reference")
        case .outside: return String(localized: "Outside reference")
        }
    }

    private var gatewayVerdictColor: Color {
        switch gateway.verdict {
        case .noReference, .stale: return .secondary
        case .within: return AppPalette.ok
        case .outside: return AppPalette.warning
        }
    }

    private func observationLabel(_ assessment: ReliabilityAssessment) -> String {
        String(
            format: String(localized: "%lld samples over %@"), assessment.sampleCount,
            durationText(assessment.observedSeconds))
    }

    private func durationText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total >= 3_600 { return "\(total / 3_600) h \(total % 3_600 / 60) min" }
        if total >= 60 { return "\(total / 60) min" }
        return "\(total) s"
    }

    private func problemRange(_ problem: ReliabilityProblem) -> String {
        let formatter =
            Calendar.current.isDate(problem.firstAt, inSameDayAs: problem.lastAt)
            ? TimeFormat.time : TimeFormat.shortDateTime
        return "\(formatter.string(from: problem.firstAt)) – \(formatter.string(from: problem.lastAt))"
    }

    private func color(for grade: ReliabilityGrade) -> Color {
        switch grade {
        case .good: return AppPalette.ok
        case .fair: return AppPalette.warning
        case .poor: return AppPalette.danger
        case .insufficient: return .secondary
        }
    }

    private var comparisonRow: some View {
        let comparison = MonitorComparison(
            samples: monitor.samples, window: comparisonWindow.interval)
        return HStack(spacing: DesignToken.Spacing.small) {
            Text("Compare").font(.caption2).foregroundColor(.secondary)
            Picker("Compare", selection: $comparisonWindow) {
                ForEach(ComparisonWindow.allCases) { window in
                    Text(window.title).tag(window)
                }
            }
            .labelsHidden()
            .frame(width: 80)

            if let current = comparison.currentAverage,
                let previous = comparison.previousAverage,
                let delta = comparison.delta
            {
                Text("Avg \(current) vs \(previous) dBm")
                    .font(.caption.monospacedDigit())
                Text(delta >= 0 ? "+\(delta)" : "\(delta)")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundColor(delta >= 0 ? AppPalette.ok : AppPalette.danger)
                Text("(\(comparison.currentSamples) vs \(comparison.previousSamples) samples)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                Text("Not enough history for the previous window.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    private var chart: some View {
        Chart(chartSamples) { sample in
            AreaMark(
                x: .value("Time", sample.at),
                y: .value("RSSI", sample.rssi)
            )
            .foregroundStyle(Color.accentColor.opacity(0.12))

            LineMark(
                x: .value("Time", sample.at),
                y: .value("RSSI", sample.rssi)
            )
            .foregroundStyle(Color.accentColor)
            .interpolationMethod(.monotone)
        }
        .chartYScale(domain: -100...(-30))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .frame(height: 150)
        .accessibilityLabel("Connected network signal history")
        .accessibilityValue(monitor.lastSample.map { "Latest \($0.rssi) dBm" } ?? "")
    }

    private var peerList: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
            HStack {
                Text("Visible networks").font(Theme.Typography.cardTitle)
                Spacer()
                Text("\(monitor.peers.count)").font(.caption).foregroundColor(.secondary)
            }

            if monitor.peers.isEmpty {
                Text("No peer samples yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(monitor.peers.prefix(15)) { peer in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(peer.ssid.isEmpty ? "Hidden network" : peer.ssid)
                                .font(.caption.bold())
                            Text("\(peer.bssid) · \(peer.band) · channel \(peer.channel)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                            Text("\(peer.averageRSSI) dBm")
                                .font(.caption.monospacedDigit())
                            Text("min \(peer.rssiMin) · max \(peer.rssiMax) · \(peer.samples)×")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        if monitor.lastSample?.bssid == peer.bssid {
                            Image(systemName: "wifi")
                                .font(.caption2)
                                .foregroundColor(.accentColor)
                                .help("Connected network")
                        }
                    }
                }
                if monitor.peers.count > 15 {
                    Text("+\(monitor.peers.count - 15) more")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var events: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Events").font(Theme.Typography.cardTitle)
                Spacer()
                Text("\(monitor.events.count)").font(.caption).foregroundColor(.secondary)
            }

            if monitor.events.isEmpty {
                Text("No transitions recorded yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(Array(monitor.events.suffix(40).reversed())) { event in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: icon(for: event.kind))
                            .foregroundColor(color(for: event.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(event.kind.title).font(.caption.bold())
                            Text(event.detail)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Text(event.at.formatted(date: .omitted, time: .standard))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private var chartSamples: [MonitorSample] {
        let samples = monitor.samples
        let maximum = 300
        guard samples.count > maximum else { return samples }
        let step = Double(samples.count) / Double(maximum)
        return (0..<maximum).map { samples[min(samples.count - 1, Int(Double($0) * step))] }
    }

    private func statistic(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title).font(.caption2).foregroundColor(.secondary)
            Text(value).font(.caption.monospacedDigit())
        }
    }

    private func icon(for kind: MonitorEventKind) -> String {
        switch kind {
        case .connected: return "wifi"
        case .disconnected: return "wifi.slash"
        case .roamed: return "arrow.triangle.2.circlepath"
        case .channelChanged: return "antenna.radiowaves.left.and.right"
        case .securityChanged: return "lock.trianglebadge.exclamationmark"
        case .weakSignal: return "exclamationmark.triangle"
        case .deauthBurst: return "bolt.trianglebadge.exclamationmark"
        case .roamingFailure: return "arrow.triangle.2.circlepath.circle"
        case .gatewayChanged: return "exclamationmark.shield"
        case .dnsMismatch: return "questionmark.circle"
        case .vpnDropped: return "lock.slash"
        case .vpnLeak: return "lock.trianglebadge.exclamationmark"
        case .newAccessPoint: return "plus.circle"
        }
    }

    private func color(for kind: MonitorEventKind) -> Color {
        switch kind {
        case .connected: return AppPalette.ok
        case .disconnected: return AppPalette.danger
        case .roamed: return AppPalette.info
        case .channelChanged: return AppPalette.warning
        case .securityChanged: return AppPalette.danger
        case .weakSignal: return AppPalette.warning
        case .deauthBurst: return AppPalette.danger
        case .roamingFailure: return AppPalette.warning
        case .gatewayChanged: return AppPalette.danger
        case .dnsMismatch: return AppPalette.warning
        case .vpnDropped: return AppPalette.danger
        case .vpnLeak: return AppPalette.warning
        case .newAccessPoint: return AppPalette.info
        }
    }

    private func color(for rssi: Int) -> Color {
        if rssi >= -60 { return AppPalette.ok }
        if rssi >= -75 { return AppPalette.warning }
        return AppPalette.danger
    }

    private func exportCSV(peers: Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = peers ? "LanFi-monitor-networks.csv" : "LanFi-monitor.csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let csv = peers ? monitor.peersCSV : monitor.csv
            try csv.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            exportError = error.localizedDescription
        }
    }
}
