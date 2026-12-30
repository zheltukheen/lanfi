import AppKit
import SwiftUI
import LanFiCore

struct InternetCheckToolView: View {
    @ObservedObject var diagnostics: DiagnosticsViewModel
    @ObservedObject var speedTest: SpeedTestToolModel
    @StateObject private var portalDoctor = CaptivePortalDoctorModel()
    @ObservedObject var toolkit: ToolkitViewModel
    private var mode: DiagnosticsRunMode {
        DiagnosticsRunMode(rawValue: toolkit.currentSubroute ?? "") ?? .quick
    }
    @State private var showAllChecks = false
    /// The report whose portal diagnosis this screen is showing, so a selected
    /// history row never displays the diagnosis of another run.
    @State private var portalReportID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let historyMessage = diagnostics.historyMessage {
                    ToolkitErrorBanner(message: historyMessage)
                }
                if diagnostics.isRunning {
                    ToolkitStatusLine(
                        text: String(localized: "Running checks…"), tone: .running,
                        isRunning: true)
                } else if speedTest.isRunning {
                    ToolkitStatusLine(
                        text: String(localized: "Measuring speed…"), tone: .running,
                        isRunning: true)
                }
                if let report = diagnostics.report {
                    verdictCard(report)
                    if let diagnosis = report.pathDiagnosis {
                        pathVerdictCard(diagnosis)
                    }
                    if isPortal(report) {
                        captivePortalCard(report)
                    }
                    pathCard(report)
                    evidenceCard(report)
                    if !diagnostics.history.isEmpty {
                        timelineCard()
                    }
                    speedSection
                } else if !diagnostics.isRunning, !speedTest.isRunning {
                    ToolkitEmptyState(
                        icon: "stethoscope",
                        title: "Check the whole path",
                        message:
                            "Tests this Mac, the router, the internet, DNS and the web, then says where the problem most likely is."
                    )
                }
            }
            .appContentPadding()
        }
        .task {
            #if DEBUG
                if DemoData.isEnabled {
                    diagnostics.loadDemoReport()
                }
            #endif
        }
        .onChange(of: diagnostics.selectedID) { _ in
            // Looking at history never starts a network probe. A new explicit
            // Check is the only way to refresh the portal diagnosis.
            portalDoctor.reset()
            portalReportID = nil
        }
    }

    private func runCheck() async {
        portalDoctor.reset()
        portalReportID = nil
        await diagnostics.run(mode: mode)
        if let report = diagnostics.latest, isPortal(report) {
            portalReportID = report.id
            await portalDoctor.run(dnsServers: report.snapshot.dnsServers)
        }
        if mode == .full {
            await speedTest.measure()
        }
    }

    private func runPortalCheck(for report: DiagnosticsReport) async {
        portalReportID = report.id
        await portalDoctor.run(dnsServers: report.snapshot.dnsServers)
    }

    /// Speed is shown only for the latest full run and only while not looking
    /// at history. An old report from another run never stands in for it.
    private var currentSpeedReport: ThroughputReport? {
        guard let latest = diagnostics.latest, let speed = speedTest.report,
            speed.testedAt >= latest.startedAt
        else { return nil }
        return speed
    }

    @ViewBuilder private var speedSection: some View {
        if diagnostics.latest?.mode == .full, !diagnostics.isViewingHistory, !speedTest.isRunning {
            if let speed = currentSpeedReport {
                speedCard(speed)
            } else {
                ToolkitErrorBanner(
                    message: speedTest.errorMessage
                        ?? String(localized: "No speed result is available for this run."))
            }
        }
    }

    private func isPortal(_ report: DiagnosticsReport) -> Bool {
        report.checks.first { $0.id == "internet" }?.value == "Captive portal"
    }

    /// The sign-in page URL, its redirect chain and the local blockers that can
    /// be named from the system state. The page is never opened on its own.
    private func captivePortalCard(_ report: DiagnosticsReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Captive portal")
                    Spacer()
                    if portalDoctor.isRunning {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(Text("Check in progress"))
                    }
                    AppButton("Check again", tone: .quiet, isEnabled: !portalDoctor.isRunning) {
                        Task { await runPortalCheck(for: report) }
                    }
                }
                if let internet = check("internet", in: report) {
                    Text(verbatim: internet.detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if portalReportID == report.id, portalDoctor.isRunning, portalDoctor.diagnosis == nil {
                    ToolkitStatusLine(
                        text: String(localized: "Checking the sign-in page…"), tone: .running,
                        isRunning: true)
                } else if portalReportID == report.id, let diagnosis = portalDoctor.diagnosis {
                    Text(diagnosis.summary)
                        .font(Theme.Typography.bodyText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let portalURL = diagnosis.portalURL {
                        Text(portalURL)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    if let title = diagnosis.pageTitle {
                        Text(String(format: String(localized: "Page title: %@"), title))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if diagnosis.hops.count > 1 {
                        SectionLabel("Redirect chain")
                        ForEach(Array(diagnosis.hops.enumerated()), id: \.offset) { _, hop in
                            HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.tight) {
                                Text("\(hop.statusCode)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundColor(.secondary)
                                    .frame(width: 34, alignment: .trailing)
                                Text(hop.url)
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    ForEach(diagnosis.findings) { finding in
                        HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.tight) {
                            Image(systemName: "info.circle")
                                .font(.caption2)
                                .foregroundColor(AppPalette.muted)
                            Text(finding.text)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: DesignToken.Spacing.compact) {
                        AppButton(
                            "Open sign-in page", systemImage: "safari", tone: .primary,
                            isEnabled: diagnosis.canOpenPortal
                        ) {
                            if let portalURL = diagnosis.portalURL,
                                let url = URL(string: portalURL)
                            {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        AppButton("Copy", tone: .secondary) {
                            Clipboard.copy(diagnosis.exportText)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    private func speedCard(_ report: ThroughputReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Speed")
                    Spacer()
                    Text(speedTimestamp(report.testedAt))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(
                        title: "Download",
                        value: ToolkitFormat.megabitsPerSecond(report.downloadMbps))
                    ToolkitMetric(
                        title: "Upload",
                        value: ToolkitFormat.megabitsPerSecond(report.uploadMbps))
                    ToolkitMetric(
                        title: "Latency",
                        value: ToolkitFormat.milliseconds(report.latencyMilliseconds))
                    ToolkitMetric(
                        title: "Responsiveness",
                        value: ToolkitFormat.roundTripsPerMinute(report.responsiveness))
                    Spacer()
                }
                if let error = speedTest.errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                }
            }
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    Picker(
                        "Mode",
                        selection: Binding(
                            get: { mode },
                            set: { toolkit.select(.internetCheck, subroute: $0 == .full ? $0.rawValue : nil) }
                        )
                    ) {
                        ForEach(DiagnosticsRunMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 190)
                    .disabled(diagnostics.isRunning || speedTest.isRunning)

                    AppButton(
                        mode == .full ? "Full Check" : "Quick Check",
                        systemImage: "arrow.clockwise", tone: .primary,
                        isBusy: diagnostics.isRunning || speedTest.isRunning,
                        isEnabled: !diagnostics.isRunning && !speedTest.isRunning
                    ) {
                        Task { await runCheck() }
                    }

                    Toggle("Monitor every 60 s", isOn: $diagnostics.autoMonitor)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    Spacer(minLength: DesignToken.Spacing.small)

                    // Live state always comes from the latest run; choosing a
                    // history row never changes it.
                    StatusPill(
                        text: diagnostics.latest?.verdict.title
                            ?? String(localized: "Not run yet"),
                        tone: diagnostics.latest.map { tone(for: $0.verdict) } ?? .neutral)
                }
                HStack(spacing: DesignToken.Spacing.compact) {
                    if diagnostics.isViewingHistory {
                        StatusPill(text: String(localized: "Viewing history"), tone: .info)
                        AppButton("Follow latest", tone: .quiet) {
                            diagnostics.followLatest()
                        }
                        .controlSize(.small)
                    } else {
                        Text(liveLastRunText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: DesignToken.Spacing.small)
                    AppButton("Export PDF…", tone: .secondary) {
                        if let report = diagnostics.report {
                            PathReportExporter.exportPDF(
                                report: report, history: diagnostics.history)
                        }
                    }
                    .disabled(diagnostics.report == nil)
                    AppButton("Copy", tone: .secondary) { diagnostics.copyReport() }
                        .disabled(diagnostics.report == nil)
                }
                Text(
                    mode == .full
                        ? "Full Check also measures download, upload, latency and responsiveness."
                        : "Quick checks the path without a speed test."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func verdictCard(_ report: DiagnosticsReport) -> some View {
        let verdict = report.verdict
        let color = tone(for: verdict).color
        return ResultHeader(
            title: Text(verbatim: verdict.title),
            glyph: .symbol(icon(for: verdict), color),
            wash: color,
            details: {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    HStack(spacing: DesignToken.Spacing.card) {
                        reportMetaItem(
                            title: "When",
                            value: report.startedAt.formatted(
                                date: .abbreviated, time: .shortened))
                        reportMetaItem(
                            title: "Network",
                            value: report.snapshot.ssid ?? report.snapshot.interfaceName ?? "—")
                        reportMetaItem(title: "Mode", value: report.mode?.title ?? "—")
                        Spacer(minLength: 0)
                    }
                    Text(verbatim: verdict.detail)
                        .font(Theme.Typography.bodyText)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !report.verdictEvidence.isEmpty {
                        LazyVGrid(
                            columns: [
                                GridItem(.adaptive(minimum: 140), spacing: DesignToken.Spacing.micro)
                            ],
                            alignment: .leading,
                            spacing: DesignToken.Spacing.micro
                        ) {
                            ForEach(report.verdictEvidence.prefix(3)) { check in
                                Text("\(Text(LocalizedStringKey(check.title))): \(check.value)")
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .padding(.horizontal, DesignToken.Spacing.small)
                                    .padding(.vertical, DesignToken.Spacing.tight)
                                    .background(
                                        DesignToken.Surface.subtleFill,
                                        in: RoundedRectangle(cornerRadius: DesignToken.Radius.badge))
                            }
                        }
                        .padding(.top, DesignToken.Spacing.hairline)
                    }
                    if report.warningCount > 0 {
                        Text(
                            String(
                                format: String(
                                    localized: report.warningCount == 1
                                        ? String.LocalizationValue("%lld warning")
                                        : String.LocalizationValue("%lld warnings")),
                                report.warningCount)
                        )
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                    }
                }
            }
        )
    }

    /// The ordered verdict: the first layer that failed gets the blame, so a
    /// slow server never reads as a bad Wi-Fi link.
    private func pathVerdictCard(_ diagnosis: PathDiagnosis) -> some View {
        let measured = diagnosis.checks.filter { $0.passed != nil }
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Where the problem is")
                    Spacer()
                    Image(systemName: ownerIcon(diagnosis.owner))
                        .foregroundColor(ownerTint(diagnosis.owner))
                }
                Text(diagnosis.owner.title)
                    .font(Theme.Typography.cardTitle)
                if measured.isEmpty {
                    Text("Not enough data")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ForEach(measured) { check in
                    HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.tight) {
                        Image(systemName: check.passed == true ? "checkmark.circle" : "exclamationmark.triangle")
                            .font(.caption2)
                            .foregroundColor(
                                check.passed == true ? AppPalette.ok : AppPalette.warning)
                        Text(check.layer.title)
                            .font(Theme.Typography.captionEmphasis)
                        Text(check.detail)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func ownerIcon(_ owner: PathOwner) -> String {
        switch owner {
        case .wifi: return "wifi.exclamationmark"
        case .localNetwork, .isp, .path: return "network"
        case .dns: return "magnifyingglass"
        case .server: return "server.rack"
        case .healthy: return "checkmark.seal"
        case .unknown: return "questionmark.circle"
        }
    }

    private func ownerTint(_ owner: PathOwner) -> Color {
        switch owner {
        case .healthy: return AppPalette.ok
        case .unknown: return AppPalette.muted
        default: return AppPalette.warning
        }
    }

    private func pathCard(_ report: DiagnosticsReport) -> some View {
        let nodes = pathNodes(report)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                SectionLabel("Path")
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(nodes.enumerated()), id: \.offset) { index, node in
                        nodeView(node)
                        if index < nodes.count - 1 {
                            connector(from: node.status, to: nodes[index + 1].status)
                                .frame(maxWidth: .infinity)
                                .padding(.top, DesignToken.Spacing.sheet)
                        }
                    }
                }
            }
        }
    }

    private func evidenceCard(_ report: DiagnosticsReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack {
                    SectionLabel("Details")
                    Spacer()
                    Text(summary(report))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                ForEach(report.verdictEvidence) { check in
                    checkRow(check)
                }
                if report.checks.count > report.verdictEvidence.count {
                    AppDisclosureGroup(isExpanded: $showAllChecks) {
                        Text(
                            String(
                                format: String(localized: "All %lld checks"),
                                report.checks.count)
                        )
                        .font(.caption.weight(.medium))
                        Spacer()
                    } content: {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                            ForEach(report.checks) { check in
                                checkRow(check)
                            }
                        }
                    }
                }
            }
        }
    }

    /// The recent runs as one table: when, who the evidence pointed at and the
    /// measured numbers of each layer. A row without a number prints a dash.
    private func timelineCard() -> some View {
        let points = PathTimeline.points(from: diagnostics.history)
        return ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel("Run history")
                    .padding(.horizontal, DesignToken.Spacing.card)
                    .padding(.top, DesignToken.Spacing.medium)
                    .padding(.bottom, DesignToken.Spacing.tight)
                if diagnostics.unreadHistoryCount > 0 {
                    Text(
                        String(
                            format: String(localized: "%lld saved history entries could not be read."),
                            diagnostics.unreadHistoryCount)
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, DesignToken.Spacing.card)
                    .padding(.bottom, DesignToken.Spacing.tight)
                }
                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "when", title: "When", minWidth: 130,
                            value: { .number($0.at.timeIntervalSince1970) }
                        ) { point in
                            Text(TimeFormat.reportDateTime.string(from: point.at))
                                .font(.caption2)
                        },
                        AppTableColumn(
                            id: "verdict", title: "Verdict", minWidth: 150,
                            value: { .text($0.owner.title) }
                        ) { point in
                            Text(point.owner.title)
                                .font(.caption)
                        },
                        AppTableColumn(
                            id: "signal", title: "Signal", minWidth: 70,
                            value: { .number($0.rssi) }
                        ) { point in
                            Text(point.rssi.map { "\($0) dBm" } ?? "—")
                                .font(.caption.monospacedDigit())
                        },
                        AppTableColumn(
                            id: "router", title: "Router", minWidth: 70,
                            value: { .number($0.gatewayMs) }
                        ) { point in
                            millisecondsCell(point.gatewayMs)
                        },
                        AppTableColumn(
                            id: "provider", title: "Provider", minWidth: 70,
                            value: { .number($0.upstreamMs) }
                        ) { point in
                            millisecondsCell(point.upstreamMs)
                        },
                        AppTableColumn(
                            id: "dns", title: "Name lookup", minWidth: 90,
                            value: { .number($0.dnsMs) }
                        ) { point in
                            millisecondsCell(point.dnsMs)
                        },
                        AppTableColumn(
                            id: "tls", title: "Secure handshake", minWidth: 110,
                            value: { .number($0.tlsMs) }
                        ) { point in
                            millisecondsCell(point.tlsMs)
                        },
                        AppTableColumn(
                            id: "firstByte", title: "Server", minWidth: 70,
                            value: { .number($0.firstByteMs) }
                        ) { point in
                            millisecondsCell(point.firstByteMs)
                        },
                    ],
                    rows: points, initialKey: "when", ascending: false,
                    selection: Binding(
                        get: { diagnostics.report?.id },
                        set: { id in
                            guard let id,
                                let run = diagnostics.history.first(where: { $0.id == id })
                            else { return }
                            diagnostics.selectHistory(run)
                        }
                    )
                )
                .frame(height: min(CGFloat(points.count) * 26 + 40, 220))
            }
        }
    }

    private func millisecondsCell(_ value: Double?) -> some View {
        Text(value.map { "\(Int($0.rounded())) ms" } ?? "—")
            .font(.caption.monospacedDigit())
            .foregroundColor(.secondary)
    }

    private func checkRow(_ check: DiagnosticCheck) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: icon(for: check.status))
                .font(.caption)
                .foregroundColor(tone(for: check.status).color)
                .frame(width: DesignToken.Layout.rowIconSlot)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                HStack(alignment: .firstTextBaseline) {
                    Text(LocalizedStringKey(check.title))
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(check.value)
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
                Text(LocalizedStringKey(check.detail))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if let recommendation = check.recommendation {
                    Text(LocalizedStringKey(recommendation))
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                }
            }
        }
        .padding(.vertical, DesignToken.Spacing.tight)
    }

    // MARK: - Path

    private struct PathNode {
        let title: String
        let value: String
        let status: DiagnosticStatus
        let icon: String
    }

    private func pathNodes(_ report: DiagnosticsReport) -> [PathNode] {
        let thisMacStatus = combinedStatus(
            for: ["wifi-link", "ipv4"], in: report)
        return [
            PathNode(
                title: String(localized: "This Mac"),
                value: report.snapshot.ssid ?? report.snapshot.interfaceName ?? "—",
                status: thisMacStatus,
                icon: "laptopcomputer"),
            PathNode(
                title: String(localized: "Router"),
                value: check("gateway", in: report)?.value ?? "—",
                status: check("gateway", in: report)?.status ?? .pending,
                icon: "wifi.router"),
            PathNode(
                title: String(localized: "Internet"),
                value: check("latency", in: report)?.value ?? "—",
                status: check("latency", in: report)?.status ?? .pending,
                icon: "globe"),
            PathNode(
                title: String(localized: "DNS"),
                value: check("dns", in: report)?.value ?? "—",
                status: check("dns", in: report)?.status ?? .pending,
                icon: "server.rack"),
            PathNode(
                title: String(localized: "Web"),
                value: check("internet", in: report)?.value ?? "—",
                status: check("internet", in: report)?.status ?? .pending,
                icon: "safari"),
        ]
    }

    private func nodeView(_ node: PathNode) -> some View {
        VStack(spacing: DesignToken.Spacing.tight) {
            ZStack {
                Circle()
                    .fill(tone(for: node.status).color.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: node.icon)
                    .font(Theme.Typography.metric)
                    .foregroundColor(tone(for: node.status).color)
            }
            Text(node.title)
                .font(Theme.Typography.captionEmphasis)
                .lineLimit(1)
            Text(node.value)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .frame(maxWidth: 100)
        }
        .frame(width: 104)
    }

    private func connector(from left: DiagnosticStatus, to right: DiagnosticStatus) -> some View {
        Rectangle()
            .fill(connectorColor(left: left, right: right))
            .frame(height: 2)
    }

    private func connectorColor(left: DiagnosticStatus, right: DiagnosticStatus) -> Color {
        if right == .fail { return AppPalette.danger.opacity(0.7) }
        if left == .pass, right == .pass { return AppPalette.ok.opacity(0.7) }
        return .secondary.opacity(0.25)
    }

    private func check(_ id: String, in report: DiagnosticsReport) -> DiagnosticCheck? {
        report.checks.first { $0.id == id }
    }

    /// A missing check leaves the node pending instead of passing by default.
    private func combinedStatus(for ids: [String], in report: DiagnosticsReport) -> DiagnosticStatus {
        let statuses = ids.compactMap { check($0, in: report)?.status }
        if statuses.contains(.fail) { return .fail }
        if statuses.contains(.warning) { return .warning }
        if statuses.contains(.running) { return .running }
        if statuses.contains(.pass) { return .pass }
        if statuses.contains(.skipped) { return .skipped }
        return .pending
    }

    private func reportMetaItem(title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(verbatim: value)
                .font(.caption2.monospacedDigit().weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var liveLastRunText: String {
        guard let latest = diagnostics.latest else { return String(localized: "Not run yet") }
        return "\(latest.summary) · \(Int(latest.duration * 1000)) ms · "
            + latest.startedAt.formatted(date: .omitted, time: .shortened)
    }

    private func speedTimestamp(_ date: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: Date()) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func summary(_ report: DiagnosticsReport) -> String {
        if report.failedCount > 0 {
            // "1 failed, 1 warnings" is the kind of copy that makes a careful
            // diagnostic look careless; pick the singular key at each count.
            let key =
                report.warningCount == 1
                ? "%lld failed, %lld warning" : "%lld failed, %lld warnings"
            return String(
                format: String(localized: String.LocalizationValue(key)),
                report.failedCount, report.warningCount)
        }
        if report.warningCount > 0 {
            let key =
                report.warningCount == 1
                ? "%lld warning, %lld passed" : "%lld warnings, %lld passed"
            return String(
                format: String(localized: String.LocalizationValue(key)),
                report.warningCount, report.passedCount)
        }
        return String(
            format: String(localized: "All %lld checks passed"), report.passedCount)
    }

    // MARK: - Status mapping

    private func tone(for verdict: DiagnosticVerdict) -> StatusTone {
        switch verdict {
        case .healthy: return .good
        case .unknown: return .neutral
        default: return .bad
        }
    }

    private func tone(for status: DiagnosticStatus) -> StatusTone {
        switch status {
        case .pass: return .good
        case .warning: return .warning
        case .fail: return .bad
        case .running: return .running
        case .pending, .skipped: return .neutral
        }
    }

    private func icon(for verdict: DiagnosticVerdict) -> String {
        switch verdict {
        case .unknown: return "questionmark.circle.fill"
        case .healthy: return "checkmark.circle.fill"
        case .localNetwork: return "wifi.exclamationmark"
        case .router: return "wifi.router"
        case .provider: return "network"
        case .dns: return "server.rack"
        case .web: return "safari"
        }
    }

    private func icon(for status: DiagnosticStatus) -> String {
        switch status {
        case .pass: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.octagon.fill"
        case .running: return "arrow.triangle.2.circlepath"
        case .pending, .skipped: return "minus.circle"
        }
    }
}
