import LanFiCore
import AppKit
import SwiftUI

/// P1 per-process traffic, read-only and opt-in. Two `nettop` snapshots one
/// second apart give per-process receive/send deltas; the output never leaves
/// the Mac. Rows group by application or process and can terminate the owning
/// process or create a local block rule.
struct ProcessTrafficToolView: View {
    @ObservedObject var rules: ConnectionRulesModel
    @StateObject private var appHistory = AppTrafficHistoryModel.shared
    @StateObject private var domainAttribution = DomainAttributionModel.shared
    @StateObject private var domainHistory = DomainTrafficHistoryModel.shared

    @AppStorage(AppSettingsKey.processTrafficEnabled.rawValue) private var enabled = false
    @State private var rows: [ProcessTrafficDelta] = []
    @State private var search = ""
    @State private var isLoading = false
    @State private var lastSampleAt: Date?
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var selectedID: String?
    @State private var groupMode: TrafficGroupMode = .application
    @State private var expanded: Set<String> = []
    @State private var killTarget: KillTarget?
    @State private var showKillConfirmation = false
    @State private var ruleDraft: BlockRuleDraft?

    private struct KillTarget: Identifiable {
        let id = UUID()
        let pids: [Int]
        let label: String
    }

    // MARK: Grouping and sorting

    private var trafficPresentation: TrafficTablePresentation {
        TrafficTablePresentation(
            rows: rows, query: search, mode: groupMode, expanded: expanded,
            selectedID: selectedID, rules: rules.rules
        ) { pid in
            ConnectionControlService.applicationName(for: pid)
        }
    }

    private var filtered: [ProcessTrafficDelta] { trafficPresentation.filtered }
    private var groups: [ProcessTrafficGroup] { trafficPresentation.groups }
    private var tableRows: [TrafficTableRow] { trafficPresentation.tableRows }
    private var matchingRows: [ProcessTrafficDelta] { trafficPresentation.matchingRows }
    private var totalReceived: Double { trafficPresentation.totalReceived }
    private var totalSent: Double { trafficPresentation.totalSent }
    private var capturePresentation: TrafficCapturePresentation {
        TrafficCapturePresentation(
            enabled: enabled, isLoading: isLoading, lastSampleAt: lastSampleAt,
            errorMessage: errorMessage)
    }
    private var captureTone: StatusTone {
        switch capturePresentation.state {
        case .off: return .neutral
        case .pending: return .warning
        case .active: return .good
        case .failed: return .bad
        }
    }

    // MARK: Body

    var body: some View {
        // As on the sockets tab, the summary and attribution cards plus the
        // table outgrow a short window once sampling starts; a plain VStack
        // overflowed and dragged the tab strip above the top edge.
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                if enabled {
                    controls
                }
                if let errorMessage {
                    ToolkitErrorBanner(message: errorMessage)
                }
                if let notice {
                    RuleNoticeBanner(text: notice) { self.notice = nil }
                }
                if enabled, !matchingRows.isEmpty {
                    ruleBanner
                }
                if enabled {
                    summary
                    // Two secondary cards side by side instead of a long stack
                    // before the table the tab exists for.
                    HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                        appHistoryCard
                        domainAttributionCard
                    }
                    domainHistoryCard
                    if !filtered.isEmpty {
                        table
                    } else if errorMessage == nil {
                        ToolkitTableEmptyState(search: $search, isLoading: isLoading, title: "No process traffic")
                    }
                } else {
                    consentCard
                }
            }
            .appContentPadding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: enabled) {
            guard enabled else {
                rows = []
                return
            }
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
        .confirmationDialog(
            "Terminate process?",
            isPresented: $showKillConfirmation,
            presenting: killTarget
        ) { target in
            Button("Terminate", role: .destructive) { terminate(target) }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            Text(
                "LanFi sends SIGTERM to \(target.label). Unsaved work in that process is lost, and macOS may refuse for processes you do not own."
            )
        }
        .sheet(item: $ruleDraft) { draft in
            BlockRuleEditorSheet(draft: draft) { rule in
                if let error = rules.add(rule) { return error }
                notice = ConnectionBlockRule.addedNotice(for: rule)
                return nil
            }
        }
    }

    private var consentCard: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                Label("Per-process traffic is opt-in", systemImage: "hand.raised")
                    .font(Theme.Typography.cardTitle)
                Text(
                    "LanFi runs Apple's read-only nettop about once every ten seconds and keeps only process names, PIDs and byte deltas in memory. Nothing is uploaded, stored or used to identify traffic."
                )
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Toggle("Enable process traffic", isOn: $enabled)
                    .toggleStyle(.switch)
                Text(
                    "nettop is read-only. macOS can hide processes owned by other users, and LanFi never asks for a password."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Text("You can turn this off at any time; rates disappear immediately.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            AppButton(
                "Refresh", systemImage: "arrow.clockwise", tone: .primary,
                isBusy: isLoading, isEnabled: !isLoading
            ) {
                Task { await refresh() }
            }
            TextField("Filter by process or PID", text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: DesignToken.Layout.controlWidthLarge)
            if isLoading { ProgressView().controlSize(.small) }
            Picker("Group", selection: $groupMode) {
                ForEach(TrafficGroupMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
            AppIconButton(
                systemImage: expanded.count == groups.count
                    ? "rectangle.compress.vertical" : "rectangle.expand.vertical",
                label: "Expand or collapse every group"
            ) {
                if expanded.count == groups.count {
                    expanded.removeAll()
                } else {
                    expanded = Set(groups.map(\.id))
                }
            }
            .buttonStyle(.borderless)
            .help("Expand or collapse every group")
            .disabled(groups.isEmpty)
            StatusPill(text: capturePresentation.state.title, tone: captureTone)
            if let lastSampleAt {
                Text("Sampled \(lastSampleAt.formatted(date: .omitted, time: .standard))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: $enabled)
                .toggleStyle(.switch)
                .controlSize(.small)
            AppButton("Copy", tone: .quiet) { copy() }
                .disabled(filtered.isEmpty)
        }
    }

    private var summary: some View {
        let totals = trafficPresentation.summary
        return AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Since the previous sample")
                Text(trafficPresentation.scopeText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let lastSampleAt {
                    Text(
                        String(
                            format: String(
                                localized: "Source: nettop (read-only) · current rate for the last sample at %@"),
                            lastSampleAt.formatted(date: .omitted, time: .standard))
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                HStack(spacing: DesignToken.Spacing.large) {
                    StatTile(value: "\(totals.total)", label: "All processes")
                    StatTile(value: "\(totals.visible)", label: "Visible", tint: AppPalette.info)
                    StatTile(value: "\(totals.selected)", label: "Selected", tint: AppPalette.ok)
                    StatTile(
                        value: "\(totals.unknown)", label: "Unknown process rows",
                        tint: totals.unknown > 0 ? AppPalette.warning : .secondary)
                    StatTile(
                        value: ProcessTrafficFormat.rate(totalReceived), label: "Download",
                        tint: AppPalette.info)
                    StatTile(
                        value: ProcessTrafficFormat.rate(totalSent), label: "Upload",
                        tint: AppPalette.warning)
                    Spacer()
                }
                Text(String(format: String(localized: "Unknown process rate: %@"), totals.unknownRateText))
                    .font(.caption2)
                    .foregroundColor(totals.unknown > 0 ? AppPalette.warning : .secondary)
            }
        }
    }

    private var ruleBanner: some View {
        RuleMatchBanner(
            title: String(
                format: String(localized: "%lld processes match an advisory rule"),
                matchingRows.count),
            message: String(
                localized: "A rule marks processes; terminating them ends the process.")
        ) {
            let pids = Array(Set(matchingRows.map(\.pid))).sorted()
            killTarget = KillTarget(
                pids: pids,
                label: pids.count == 1
                    ? String(localized: "1 process")
                    : String(localized: "\(pids.count) processes"))
            showKillConfirmation = true
        }
    }

    /// P3.6: host names per app, from HAR hints and cached reverse DNS.
    private var domainAttributionCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Contacted domains")
                    if domainAttribution.isSampling { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton("Refresh") {
                        Task { await domainAttribution.sampleNow() }
                    }
                    AppButton("Export CSV…", systemImage: "square.and.arrow.up") {
                        domainAttribution.exportCSV()
                    }
                }
                let attributionPresentation = DomainAttributionPresentation(
                    attribution: domainAttribution.attribution,
                    unknownEndpoints: domainAttribution.unknownEndpoints)
                let summaries = attributionPresentation.rows
                if summaries.isEmpty {
                    Text(
                        "No domains attributed yet. Names come from a HAR opened on HTTP Traffic and from cached reverse DNS of the remote endpoints in the connection list; sampling runs while Process Traffic is on."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(attributionPresentation.sourceSummary)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    ForEach(summaries, id: \.app) { entry in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Text(entry.app).font(.caption).lineLimit(1)
                            Spacer(minLength: DesignToken.Spacing.small)
                            Text(entry.domain)
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(entry.source?.title ?? String(localized: "Unknown source"))
                                .font(.caption2)
                                .foregroundColor(entry.isUncertain ? AppPalette.warning : .secondary)
                                .help(
                                    entry.source?.detail
                                        ?? String(localized: "The source of this name is unknown."))
                            Text("\(entry.hits)")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
                Text(
                    "Only host names are stored. Paths, query strings, cookies and payload are never read, and LanFi's own connections are excluded."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// P3.6: the week of hourly per-domain totals HAR archives feed.
    private var domainHistoryCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Domain history")
                    Spacer()
                    AppButton("Export CSV…", systemImage: "square.and.arrow.up") {
                        domainHistory.exportCSV()
                    }
                }
                if domainHistory.topDomainsToday.isEmpty {
                    Text(
                        "No domain traffic recorded yet. Open a HAR on HTTP Traffic; only host names and the bytes each request transferred are kept."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Today total (history, not current rate)",
                            value: TrafficByteFormat.string(domainHistory.todayTotal.total))
                        Spacer()
                        if let recorded = domainHistory.lastRecordedAt {
                            Text(
                                String(
                                    format: String(localized: "From HAR captures · last recorded %@"),
                                    recorded.formatted(date: .omitted, time: .shortened))
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        }
                    }
                    ForEach(domainHistory.topDomainsToday, id: \.domain) { entry in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Text(entry.domain)
                                .font(.caption2.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: DesignToken.Spacing.small)
                            Text(TrafficByteFormat.string(entry.volume.total))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(
                        "Seven days of hourly byte totals per host, folded from HAR archives opened in LanFi. Only host names and measured transfer sizes are stored; paths, query strings, cookies and payload are never read."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// P3.6: the week of hourly per-app totals this screen feeds.
    private var appHistoryCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("App history")
                    if appHistory.isSampling { ProgressView().controlSize(.mini) }
                    Spacer()
                    AppButton("Export CSV…", systemImage: "square.and.arrow.up") {
                        appHistory.exportCSV()
                    }
                }
                if appHistory.topAppsToday.isEmpty {
                    Text(
                        "Nothing recorded yet. Totals are sampled every 5 minutes while Process Traffic is on."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                } else {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Today total (history, not current rate)",
                            value: TrafficByteFormat.string(appHistory.todayTotal.total))
                        Spacer()
                        if let sampled = appHistory.lastSampleAt {
                            Text(
                                String(
                                    format: String(localized: "History sampled every 5 minutes · last %@"),
                                    sampled.formatted(date: .omitted, time: .shortened))
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        }
                    }
                    ForEach(appHistory.topAppsToday, id: \.app) { entry in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Text(entry.app)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer(minLength: DesignToken.Spacing.small)
                            Text(TrafficByteFormat.string(entry.volume.total))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(
                        "Seven days of hourly byte totals per app, LanFi's own traffic excluded. Byte totals only; contacted hosts are attributed separately above, never from payload."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var table: some View {
        AppTable(
            columns: columns,
            rows: tableRows,
            initialKey: "download",
            ascending: false,
            selection: Binding(
                get: { trafficPresentation.selectedRowID },
                set: { selectedID = $0 }),
            grouping: AppTableGrouping(isSectionStart: { row in
                if case .group = row { return true }
                return false
            }),
            onActivate: activate,
            rowMenu: { trafficRowMenu($0) }
        )
        .frame(minHeight: ToolkitTableHeight.rows(tableRows.count, maximum: 640))
        .appTableSurface()
    }

    private var columns: [AppTableColumn<TrafficTableRow>] {
        [
            AppTableColumn(
                id: "process", title: "Process", minWidth: 170,
                value: { .text(processName($0)) }
            ) { processCell($0) },
            AppTableColumn(
                id: "pid", title: "PID", minWidth: AppColumnWidth.short,
                value: { .number(pidValue($0)) }
            ) { row in
                Text(pidLabel(row))
                    .monospacedDigit()
                    .foregroundColor(isGroup(row) ? .secondary : .primary)
            },
            AppTableColumn(
                id: "download", title: "Download", minWidth: AppColumnWidth.compact,
                value: { .number(download($0)) }
            ) { row in
                Text(ProcessTrafficFormat.rate(download(row)))
                    .monospacedDigit()
                    .foregroundColor(AppPalette.info)
            },
            AppTableColumn(
                id: "upload", title: "Upload", minWidth: AppColumnWidth.compact,
                value: { .number(upload($0)) }
            ) { row in
                Text(ProcessTrafficFormat.rate(upload(row)))
                    .monospacedDigit()
                    .foregroundColor(AppPalette.warning)
            },
            AppTableColumn(
                id: "transferred", title: "Transferred", minWidth: AppColumnWidth.compact,
                value: { .number(Double(transferred($0))) }
            ) { row in
                Text(ProcessTrafficFormat.bytes(transferred(row)))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "actions", title: "", minWidth: 58, isSortable: false,
                value: { _ in .none }
            ) { row in
                HStack(spacing: DesignToken.Spacing.tight) {
                    Button {
                        prepareKill(row)
                    } label: {
                        Image(systemName: "xmark.octagon")
                            .foregroundColor(AppPalette.danger)
                    }
                    .buttonStyle(.borderless)
                    .help("Terminate this process")
                    .accessibilityLabel("Terminate this process")
                    blockMenu(row)
                }
            },
        ]
    }

    @ViewBuilder
    private func processCell(_ row: TrafficTableRow) -> some View {
        switch row {
        case .group(let group):
            HStack(spacing: DesignToken.Spacing.micro) {
                // The row itself toggles the group; the chevron is only the
                // affordance. It used to be a tiny button that swallowed the
                // click, so the group opened only when the triangle was hit.
                Image(
                    systemName: expanded.contains(group.id)
                        ? "chevron.down" : "chevron.right"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .frame(width: 12)
                Text(group.name)
                    .font(.caption.weight(.medium))
                Text("\(group.rows.count)")
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, DesignToken.Spacing.tight)
                    .background(DesignToken.Surface.controlFill, in: Capsule())
            }
        case .process(let process):
            HStack(spacing: DesignToken.Spacing.tight) {
                if !rules.rules.isEmpty,
                    ConnectionBlockRuleMatcher.matches(
                        process: process.process, pid: process.pid, rules: rules.rules)
                {
                    Image(systemName: "shield.fill")
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                        .help("Matches a block rule")
                }
                Text(process.process)
            }
            .padding(.leading, DesignToken.Layout.contentPadding)
        }
    }

    private func processName(_ row: TrafficTableRow) -> String {
        switch row {
        case .group(let group): return group.name
        case .process(let process): return process.process
        }
    }

    private func pidValue(_ row: TrafficTableRow) -> Int {
        switch row {
        case .group(let group): return group.rows.map(\.pid).min() ?? 0
        case .process(let process): return process.pid
        }
    }

    private func activate(_ row: TrafficTableRow) {
        guard case .group(let group) = row else { return }
        toggle(group.id)
    }

    @ViewBuilder
    private func trafficRowMenu(_ row: TrafficTableRow) -> some View {
        switch row {
        case .group(let group):
            Button(expanded.contains(group.id) ? "Collapse group" : "Expand group") {
                toggle(group.id)
            }
            Button("Copy group") {
                copyToPasteboard(
                    "\(group.name)\t\(group.rows.count)\t\(group.totalBytes)")
            }
            Divider()
            ruleActions(row)
            Divider()
            Button("Terminate \(group.name)", role: .destructive) { prepareKill(row) }
        case .process(let process):
            Button("Copy row") {
                copyToPasteboard(
                    "\(process.process)\t\(process.pid)\t\(process.totalBytes)")
            }
            Divider()
            ruleActions(row)
            Divider()
            Button("Terminate \(process.process)", role: .destructive) { prepareKill(row) }
        }
    }

    /// A right-click on any traffic row creates a rule without opening the
    /// shield submenu; the generic editor starts from the process and its PID.
    @ViewBuilder
    private func ruleActions(_ row: TrafficTableRow) -> some View {
        if let target = ruleTarget(row) {
            ConnectionRuleActions(
                target: target, rules: rules,
                onDraft: { ruleDraft = $0 },
                onNotice: { notice = $0 })
        }
    }

    private func ruleTarget(_ row: TrafficTableRow) -> ConnectionRuleActionTarget? {
        switch row {
        case .group(let group):
            guard let first = group.rows.first else { return nil }
            return ruleTarget(pid: first.pid, process: group.name)
        case .process(let process):
            return ruleTarget(pid: process.pid, process: process.process)
        }
    }

    private func ruleTarget(pid: Int, process: String) -> ConnectionRuleActionTarget {
        ConnectionRuleActionTarget(
            application: appName(pid, fallback: process), process: process, pid: pid,
            port: nil, host: nil, user: nil, note: "From traffic row PID \(pid)")
    }

    private func copyToPasteboard(_ text: String) {
        Clipboard.copy(text)
    }

    // MARK: Row helpers

    private func isGroup(_ row: TrafficTableRow) -> Bool {
        if case .group = row { return true }
        return false
    }

    private func download(_ row: TrafficTableRow) -> Double {
        switch row {
        case .group(let group): return group.receivedBytesPerSecond
        case .process(let process): return process.receivedBytesPerSecond
        }
    }

    private func upload(_ row: TrafficTableRow) -> Double {
        switch row {
        case .group(let group): return group.sentBytesPerSecond
        case .process(let process): return process.sentBytesPerSecond
        }
    }

    private func transferred(_ row: TrafficTableRow) -> UInt64 {
        switch row {
        case .group(let group): return group.totalBytes
        case .process(let process): return process.totalBytes
        }
    }

    private func pidLabel(_ row: TrafficTableRow) -> String {
        switch row {
        case .group(let group):
            let pids = group.rows.map(\.pid).sorted()
            if pids.count == 1 { return "\(pids[0])" }
            return "\(pids.prefix(2).map(String.init).joined(separator: ", "))…"
        case .process(let process): return "\(process.pid)"
        }
    }

    private func toggle(_ id: String) {
        if expanded.contains(id) {
            expanded.remove(id)
        } else {
            expanded.insert(id)
        }
    }

    private func prepareKill(_ row: TrafficTableRow) {
        switch row {
        case .group(let group):
            let pids = Array(Set(group.rows.map(\.pid))).sorted()
            killTarget = KillTarget(
                pids: pids,
                label: pids.count == 1
                    ? "\(group.name) (\(pids[0]))"
                    : "\(group.name) — \(pids.count) processes")
        case .process(let process):
            killTarget = KillTarget(
                pids: [process.pid], label: "\(process.process) (\(process.pid))")
        }
        showKillConfirmation = true
    }

    private func terminate(_ target: KillTarget) {
        var failures: [String] = []
        for pid in target.pids {
            let result = ConnectionControlService.terminate(pid: pid)
            if !result.succeeded { failures.append(result.message) }
        }
        if failures.isEmpty {
            notice = String(localized: "Sent SIGTERM to \(target.pids.count) process(es).")
        } else {
            errorMessage = failures.joined(separator: "\n")
        }
        Task { await refresh() }
    }

    @ViewBuilder
    private func blockMenu(_ row: TrafficTableRow) -> some View {
        if let target = ruleTarget(row) {
            RuleShieldMenu {
                ConnectionRuleActions(
                    target: target, rules: rules,
                    onDraft: { ruleDraft = $0 },
                    onNotice: { notice = $0 })
            }
        }
    }

    private func appName(_ pid: Int, fallback: String) -> String {
        ConnectionControlService.applicationName(for: pid) ?? fallback
    }

    // MARK: Data

    @MainActor
    private func refresh() async {
        guard enabled, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            rows = try await ProcessTrafficService.sample()
            lastSampleAt = Date()
        } catch {
            errorMessage = String(
                format: String(localized: "Could not refresh processes: %@"), error.localizedDescription)
        }
        isLoading = false
    }

    private func copy() {
        Clipboard.copy(
            TrafficTablePresentation.copyText(
                rows: filtered, selectedID: selectedID, scope: .visible))
    }
}
