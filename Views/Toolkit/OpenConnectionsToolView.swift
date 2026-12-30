import AppKit
import SwiftUI
import LanFiCore

/// P1.8 Connections: read-only `lsof -nP -iTCP` grouped by socket or process.
/// Every row can terminate its owning process and create a local block rule;
/// nothing is installed in the kernel, so the screen says what it can and
/// cannot enforce.
struct OpenConnectionsToolView: View {
    @ObservedObject var rules: ConnectionRulesModel

    @StateObject private var watcher = ListenerWatcher.shared
    @StateObject private var descriptions = ServiceDescriptionResolver.shared

    @State private var connections: [OpenConnection] = []
    @State private var includeListeners = false
    @State private var includeUDP = false
    @State private var search = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var selectedID: String?
    @State private var lastRefreshedAt: Date?
    @State private var groupMode: SocketGroupMode = .socket
    @State private var expanded: Set<String> = []
    @State private var killTarget: KillTarget?
    @State private var showKillConfirmation = false
    @State private var ruleDraft: BlockRuleDraft?

    // MARK: Rows

    private struct KillTarget: Identifiable {
        let id = UUID()
        let pids: [Int]
        let label: String
    }

    private var tablePresentation: ConnectionsTablePresentation {
        ConnectionsTablePresentation(
            connections: connections, query: search, mode: groupMode,
            expanded: expanded, selectedID: selectedID, rules: rules.rules)
    }

    private var filtered: [OpenConnection] { tablePresentation.filtered }
    private var groups: [ConnectionSocketGroup] { tablePresentation.groups }
    private var tableRows: [ConnectionTableRow] { tablePresentation.rows }
    private var matchingConnections: [OpenConnection] { tablePresentation.matchingConnections }
    private var watchTone: StatusTone {
        switch watchPresentation.state {
        case .active: return .good
        case .failed: return .bad
        case .pending: return .warning
        case .off: return .neutral
        }
    }

    private var watchPresentation: ListenerWatchPresentation {
        ListenerWatchPresentation(
            isWatching: watcher.isWatching, isSampling: watcher.isSampling,
            lastSampleAt: watcher.lastSampleAt, errorMessage: watcher.errorMessage)
    }

    // MARK: Body

    var body: some View {
        // The summary, the watcher card and a tall table together are taller
        // than a short window; a plain VStack overflowed and dragged the tabs
        // and the tool header above the top edge. Scrolling keeps them in place.
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                controls
                if let errorMessage {
                    ToolkitErrorBanner(message: errorMessage)
                }
                if let notice {
                    RuleNoticeBanner(text: notice) { self.notice = nil }
                }
                if !matchingConnections.isEmpty {
                    ruleBanner
                }
                summary
                if !filtered.isEmpty {
                    table
                } else if errorMessage == nil {
                    ToolkitTableEmptyState(search: $search, isLoading: isLoading, title: "No open connections")
                }
                watcherCard
            }
            .appContentPadding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            #if DEBUG
                if DemoData.isEnabled { return }
            #endif
            watcher.restoreFromSettings()
            await refresh()
        }
        .confirmationDialog(
            "Terminate process?",
            isPresented: $showKillConfirmation,
            presenting: killTarget
        ) { target in
            Button("Terminate", role: .destructive) {
                terminate(target)
            }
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

    private var controls: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            AppButton(
                "Refresh", systemImage: "arrow.clockwise", tone: .primary,
                isBusy: isLoading, isEnabled: !isLoading
            ) {
                Task { await refresh() }
            }
            TextField("Filter by process, address or PID", text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: DesignToken.Layout.controlWidthLarge)
            if isLoading { ProgressView().controlSize(.small) }
            Picker("Group", selection: $groupMode) {
                ForEach(SocketGroupMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
            filtersMenu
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
            .disabled(groups.isEmpty)
            Spacer()
            AppButton("Copy", tone: .quiet) { copy() }
                .disabled(filtered.isEmpty)
        }
    }

    /// The switches used to fill the toolbar with four labels. They are still
    /// one click away, but the row now reads as a search field and a table.
    private var filtersMenu: some View {
        Menu {
            Toggle("Include listening sockets", isOn: $includeListeners)
            Toggle("Include UDP listeners", isOn: $includeUDP)
            Divider()
            Toggle("Watch listeners", isOn: watchBinding)
            Button("Sample now") { Task { await watcher.sampleNow() } }
                .disabled(!watcher.isWatching || watcher.isSampling)
        } label: {
            Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
        }
        .appMenuStyle()
        .help("Sockets to include and the listener watch")
        .onChange(of: includeListeners) { _ in
            Task { await refresh() }
        }
        .onChange(of: includeUDP) { _ in
            Task { await refresh() }
        }
    }

    private var summary: some View {
        let totals = tablePresentation.summary
        return AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                Text(tablePresentation.scopeText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let lastRefreshedAt {
                    Text(
                        String(
                            format: String(
                                localized: "Source: lsof (read-only) · updated %@ · not all sockets may be visible"),
                            lastRefreshedAt.formatted(date: .omitted, time: .standard))
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                HStack(spacing: DesignToken.Spacing.large) {
                    StatTile(value: "\(totals.total)", label: "All sockets")
                    StatTile(value: "\(totals.visible)", label: "Visible", tint: AppPalette.info)
                    StatTile(value: "\(totals.selected)", label: "Selected", tint: AppPalette.ok)
                    StatTile(
                        value: "\(connections.filter(\.isListener).count)", label: "Listening",
                        tint: AppPalette.warning)
                    StatTile(
                        value: "\(connections.filter { $0.exposure.isLANReachable }.count)",
                        label: "Reachable", tint: AppPalette.danger)
                    StatTile(
                        value: "\(totals.unknown)", label: "Unknown exposure",
                        tint: totals.unknown > 0 ? AppPalette.warning : .secondary)
                    Spacer()
                }
                Text(String(format: String(localized: "Unknown exposure rate: %@"), totals.unknownRateText))
                    .font(.caption2)
                    .foregroundColor(totals.unknown > 0 ? AppPalette.warning : .secondary)
                if connections.isEmpty {
                    Text(
                        "No TCP connections were returned. lsof can hide other users' sockets without root; this screen never asks for a password."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var ruleBanner: some View {
        RuleMatchBanner(
            title: String(
                format: String(localized: "%lld sockets match an advisory rule"),
                matchingConnections.count),
            message: String(
                localized: "A rule marks sockets; terminating them ends the owning processes.")
        ) {
            let pids = Array(Set(matchingConnections.map(\.pid))).sorted()
            killTarget = KillTarget(
                pids: pids,
                label: pids.count == 1
                    ? String(localized: "1 process")
                    : String(localized: "\(pids.count) processes"))
            showKillConfirmation = true
        }
    }

    private var table: some View {
        AppTable(
            columns: columns,
            rows: tableRows,
            initialKey: "process",
            selection: Binding(
                get: { tablePresentation.selectedRowID },
                set: { selectedID = $0 }),
            grouping: AppTableGrouping(isSectionStart: { row in
                if case .group = row { return true }
                return false
            }),
            onActivate: activate,
            rowMenu: { rowMenu($0) }
        )
        .frame(minHeight: ToolkitTableHeight.rows(tableRows.count, maximum: 640))
        .appTableSurface()
    }

    private var columns: [AppTableColumn<ConnectionTableRow>] {
        [
            AppTableColumn(
                id: "process", title: "Process", minWidth: 170,
                value: { .text(processName($0)) }
            ) { processCell($0) },
            AppTableColumn(
                id: "pid", title: "PID", minWidth: AppColumnWidth.short,
                value: { .number(pidValue($0)) }
            ) { row in
                Text(pidLabel(row)).monospacedDigit()
                    .foregroundColor(isGroup(row) ? .secondary : .primary)
            },
            AppTableColumn(
                id: "user", title: "User", minWidth: AppColumnWidth.compact,
                value: { .text(primary($0)?.user) }
            ) { Text(primary($0)?.user ?? "—") },
            AppTableColumn(
                id: "service", title: "Service", minWidth: AppColumnWidth.medium,
                value: { .text(serviceTitle($0)) }
            ) { serviceLabel($0) },
            AppTableColumn(
                id: "local", title: "Local", minWidth: AppColumnWidth.long,
                value: { .text(localText($0)) }
            ) { Text(localDisplay($0)).monospaced() },
            AppTableColumn(
                id: "exposure", title: "Exposure", minWidth: AppColumnWidth.compact,
                value: { .text(primary($0)?.exposure.title) }
            ) { exposureLabel($0) },
            AppTableColumn(
                id: "remote", title: "Remote", minWidth: AppColumnWidth.long,
                value: { .text(remoteLabel($0)) }
            ) { row in
                Text(remoteLabel(row))
                    .monospaced()
                    .foregroundColor(isGroup(row) ? .secondary : .primary)
            },
            AppTableColumn(
                id: "state", title: "State", minWidth: AppColumnWidth.compact,
                value: { .text(stateText($0)) }
            ) { stateLabel($0) },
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
                    .help("Terminate the process owning this row")
                    .accessibilityLabel("Terminate the process owning this row")
                    blockMenu(row)
                }
            },
        ]
    }

    @ViewBuilder
    private func processCell(_ row: ConnectionTableRow) -> some View {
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
                Text(group.displayProcess)
                    .font(.caption.weight(.medium))
                Text("\(group.connections.count)")
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, DesignToken.Spacing.tight)
                    .background(DesignToken.Surface.controlFill, in: Capsule())
            }
        case .connection(let connection):
            HStack(spacing: DesignToken.Spacing.tight) {
                if !rules.rules.isEmpty,
                    ConnectionBlockRuleMatcher.matches(connection, rules: rules.rules)
                {
                    Image(systemName: "shield.fill")
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                        .help("Matches a block rule")
                }
                Text(connection.process)
            }
            .padding(.leading, DesignToken.Layout.contentPadding)
        }
    }

    @ViewBuilder
    private func rowMenu(_ row: ConnectionTableRow) -> some View {
        switch row {
        case .group(let group):
            Button(expanded.contains(group.id) ? "Collapse group" : "Expand group") {
                toggle(group.id)
            }
            Button("Copy group") {
                let lines = [group.displayProcess, group.local, group.stateSummary]
                copyToPasteboard(lines.joined(separator: "\t"))
            }
            Divider()
            ruleActions(connection: primary(row))
            Divider()
            Button("Terminate \(group.displayProcess)", role: .destructive) {
                prepareKill(row)
            }
        case .connection(let connection):
            Button("Copy socket") { copyToPasteboard(connection.contextText) }
            Divider()
            ruleActions(connection: connection)
            Divider()
            Button("Terminate \(connection.process)", role: .destructive) {
                prepareKill(row)
            }
        }
    }

    /// Rule actions sit directly in the row menu. The in-cell shield Menu is
    /// fine for the compact affordance, but a right-click on any socket should
    /// offer "create a rule" without a submenu, and the editor should open
    /// pre-filled from that connection rather than from the app alone.
    @ViewBuilder
    private func ruleActions(connection: OpenConnection?) -> some View {
        if let connection {
            ConnectionRuleActions(
                target: ruleTarget(connection), rules: rules,
                onDraft: { ruleDraft = $0 },
                onNotice: { notice = $0 })
        }
    }

    private func ruleTarget(_ connection: OpenConnection) -> ConnectionRuleActionTarget {
        ConnectionRuleActionTarget(
            application: connection.applicationName,
            process: connection.process,
            pid: connection.pid,
            port: connection.remotePort ?? connection.localPort,
            host: connection.remote == "—" ? nil : connection.remoteHost,
            user: connection.user,
            note: String(
                localized:
                    "From \(connection.process) (\(connection.pid)) · \(connection.local) → \(connection.remote)"
            ))
    }

    private func activate(_ row: ConnectionTableRow) {
        guard case .group(let group) = row else { return }
        toggle(group.id)
    }

    private func copyToPasteboard(_ text: String) {
        Clipboard.copy(text)
    }

    // MARK: Row helpers

    private func primary(_ row: ConnectionTableRow) -> OpenConnection? {
        switch row {
        case .group(let group): return group.connections.first
        case .connection(let connection): return connection
        }
    }

    private func isGroup(_ row: ConnectionTableRow) -> Bool {
        if case .group = row { return true }
        return false
    }

    private func pidLabel(_ row: ConnectionTableRow) -> String {
        switch row {
        case .group(let group):
            let pids = Array(Set(group.connections.map(\.pid))).sorted()
            if pids.count == 1 { return "\(pids[0])" }
            return "\(pids.prefix(2).map(String.init).joined(separator: ", "))…"
        case .connection(let connection): return "\(connection.pid)"
        }
    }

    /// P3.10: the bundled offline catalogue answers for the process; unknown
    /// names stay "Unknown service" and carry the raw name in the tooltip.
    @ViewBuilder
    private func serviceLabel(_ row: ConnectionTableRow) -> some View {
        if let connection = primary(row) {
            let description = descriptions.description(forProcess: connection.process)
            Text(description.title)
                .font(.caption2)
                .lineLimit(1)
                .foregroundColor(description.source == .unknown ? .secondary : .primary)
                .help("\(description.category) · \(connection.process)")
        } else {
            Text("—")
        }
    }

    @ViewBuilder
    private func exposureLabel(_ row: ConnectionTableRow) -> some View {
        if let connection = primary(row) {
            let exposure = connection.exposure
            Text(exposure.title)
                .font(.caption2)
                .foregroundColor(
                    exposure.isLANReachable ? AppPalette.warning : .secondary
                )
                .help(exposure.detail)
        } else {
            Text("—")
        }
    }

    private var watchBinding: Binding<Bool> {
        Binding(
            get: { watcher.isWatching },
            set: { enabled in
                if enabled {
                    Task { _ = await MonitorNotifier.shared.requestAuthorization() }
                }
                watcher.setWatching(enabled)
            }
        )
    }

    @ViewBuilder
    private var watcherCard: some View {
        if watcher.isWatching || !watcher.changes.isEmpty {
            AppCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack(spacing: DesignToken.Spacing.small) {
                        SectionLabel("Listener watch")
                        StatusPill(
                            text: watchPresentation.state.title,
                            tone: watchTone)
                        if watcher.isSampling { ProgressView().controlSize(.mini) }
                        Spacer()
                        if let at = watcher.lastSampleAt {
                            Text("Last sampled \(at.formatted(date: .omitted, time: .standard))")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        AppButton(
                            "Sample now", isBusy: watcher.isSampling,
                            isEnabled: !watcher.isSampling
                        ) {
                            Task { await watcher.sampleNow() }
                        }
                        AppButton(
                            "Clear", tone: .quiet, isEnabled: !watcher.changes.isEmpty
                        ) {
                            watcher.clearChanges()
                        }
                    }

                    Text(watchPresentation.sourceText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let error = watcher.errorMessage {
                        Text(error)
                            .font(.caption2)
                            .foregroundColor(AppPalette.danger)
                    } else if watcher.changes.isEmpty {
                        Text("No listener changes yet. Watching samples lsof every 30 s.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(watcher.changes.prefix(6)) { change in
                            HStack(spacing: DesignToken.Spacing.micro) {
                                Image(
                                    systemName: change.kind == .opened
                                        ? "plus.circle.fill" : "minus.circle.fill"
                                )
                                .font(.caption2)
                                .foregroundColor(
                                    change.kind == .opened
                                        ? AppPalette.warning : AppPalette.muted)
                                Text(change.listener.label)
                                    .font(.caption.monospaced())
                                Text(change.listener.exposure.title)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(
                                    change.at.formatted(date: .omitted, time: .standard)
                                )
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func processName(_ row: ConnectionTableRow) -> String {
        switch row {
        case .group(let group): return group.displayProcess
        case .connection(let connection): return connection.process
        }
    }

    private func pidValue(_ row: ConnectionTableRow) -> Int {
        switch row {
        case .group(let group): return group.connections.map(\.pid).min() ?? 0
        case .connection(let connection): return connection.pid
        }
    }

    private func serviceTitle(_ row: ConnectionTableRow) -> String {
        guard let connection = primary(row) else { return "" }
        return descriptions.description(forProcess: connection.process).title
    }

    private func localText(_ row: ConnectionTableRow) -> String {
        switch row {
        case .group(let group): return group.local
        case .connection(let connection): return connection.local
        }
    }

    /// The protocol used to have its own column for a two-word value; it now
    /// prefixes the address, which is where it is actually read.
    private func localDisplay(_ row: ConnectionTableRow) -> String {
        guard let connection = primary(row) else { return localText(row) }
        return "\(connection.protocolName) \(localText(row))"
    }

    private func stateText(_ row: ConnectionTableRow) -> String {
        switch row {
        case .group(let group): return group.stateSummary
        case .connection(let connection): return connection.state
        }
    }

    private func remoteLabel(_ row: ConnectionTableRow) -> String {
        switch row {
        case .group(let group):
            let remote = group.remoteCount
            return remote == 0 ? "—" : String(localized: "\(remote) remote")
        case .connection(let connection): return connection.remote
        }
    }

    @ViewBuilder
    private func stateLabel(_ row: ConnectionTableRow) -> some View {
        switch row {
        case .group(let group):
            Text(group.stateSummary)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .help(group.stateSummary)
        case .connection(let connection):
            Text(connection.state)
                .foregroundColor(connection.isListening ? AppPalette.warning : .secondary)
        }
    }

    private func toggle(_ id: String) {
        if expanded.contains(id) {
            expanded.remove(id)
        } else {
            expanded.insert(id)
        }
    }

    private func prepareKill(_ row: ConnectionTableRow) {
        let rows: [OpenConnection]
        let label: String
        switch row {
        case .group(let group):
            rows = group.connections
            label = group.displayProcess
        case .connection(let connection):
            rows = [connection]
            label = "\(connection.process) (\(connection.pid))"
        }
        let pids = Array(Set(rows.map(\.pid))).sorted()
        killTarget = KillTarget(
            pids: pids,
            label: pids.count == 1 ? label : "\(label) — \(pids.count) processes")
        showKillConfirmation = true
    }

    private func terminate(_ target: KillTarget) {
        var failures: [String] = []
        for pid in target.pids {
            let result = ConnectionControlService.terminate(pid: pid)
            if !result.succeeded { failures.append(result.message) }
        }
        if failures.isEmpty {
            notice = String(
                localized: "Sent SIGTERM to \(target.pids.count) process(es).")
        } else {
            errorMessage = failures.joined(separator: "\n")
        }
        Task { await refresh() }
    }

    @ViewBuilder
    private func blockMenu(_ row: ConnectionTableRow) -> some View {
        if let connection = primary(row) {
            RuleShieldMenu {
                ruleActions(connection: connection)
            }
        }
    }

    // MARK: Data

    @MainActor
    private func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            connections = try await OpenConnectionsService.fetch(
                includeListeners: includeListeners, includeUDP: includeUDP)
            lastRefreshedAt = Date()
        } catch {
            errorMessage = String(
                format: String(localized: "Could not refresh connections: %@"), error.localizedDescription)
        }
        isLoading = false
    }

    private func copy() {
        Clipboard.copy(
            ConnectionsTablePresentation.copyText(
                connections: filtered, selectedID: selectedID, scope: .visible))
    }
}

/// The rule editor sheet is shared by the Sockets screen and the Rules tab.
///
/// The default path is a list: running processes and installed applications can
/// be picked and searched, and the rule is filled in from the choice. Typing a
/// value by hand is still there as the "Custom" source for hosts, ports and
/// users that no catalog can enumerate.
struct BlockRuleEditorSheet: View {
    enum Source: String, CaseIterable, Identifiable {
        case running
        case applications
        case custom

        var id: String { rawValue }

        var title: String {
            switch self {
            case .running: return String(localized: "Running apps")
            case .applications: return String(localized: "Apps")
            case .custom: return String(localized: "Custom value")
            }
        }

        var icon: String {
            switch self {
            case .running: return "bolt.horizontal.circle"
            case .applications: return "square.grid.2x2"
            case .custom: return "character.cursor.ibeam"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var source: Source
    @State private var scope: BlockRuleScope
    @State private var value: String
    @State private var note: String
    @State private var search = ""
    @State private var targets: [RuleTarget] = []
    @State private var isLoadingTargets = true
    /// Identity of the rule being edited; nil when the sheet creates a new one.
    @State private var ruleID: UUID?
    @State private var createdAt: Date
    @State private var isEnabled: Bool
    @State private var applyError: String?
    /// Returns a message when the store refused the rule; the sheet stays open.
    let onSave: (ConnectionBlockRule) -> String?

    init(draft: BlockRuleDraft, source: Source? = nil, onSave: @escaping (ConnectionBlockRule) -> String?) {
        _scope = State(initialValue: draft.scope)
        _value = State(initialValue: draft.value)
        _note = State(initialValue: draft.note ?? "")
        _ruleID = State(initialValue: draft.ruleID)
        _createdAt = State(initialValue: draft.createdAt ?? Date())
        _isEnabled = State(initialValue: draft.isEnabled)
        // Editing always starts from the manual editor, where the scope and
        // value can be changed; a new empty draft starts from the pickable
        // list, and a draft that already carries a value (a row's context menu)
        // keeps the manual editor.
        _source = State(
            initialValue: source ?? (draft.ruleID != nil || !draft.value.isEmpty ? .custom : .running))
        self.onSave = onSave
    }

    private var isEditing: Bool { ruleID != nil }

    @ViewBuilder
    private var rulePreview: some View {
        let preview = RuleEditorPreview(scope: scope, value: value)
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                SectionLabel("Action preview")
                Text("\(preview.scopeTitle): \(preview.value.isEmpty ? "—" : preview.value)")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                Text(verbatim: "\(preview.templateTitle) · \(preview.templateDetail)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Rule enabled", isOn: $isEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
        }
    }

    private var trimmed: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var filteredTargets: [RuleTarget] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let kind: RuleTarget.Kind = source == .applications ? .application : .running
        return targets.filter { target in
            guard target.kind == kind else { return false }
            guard !query.isEmpty else { return true }
            return target.name.lowercased().contains(query)
                || target.detail.lowercased().contains(query)
                || target.value.lowercased().contains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            AppSheetHeader(
                icon: "nosign",
                title: isEditing ? "Edit block rule" : "Add rule",
                subtitle: LocalizedStringKey(RuleEnforcement.advisory.summary)
            ) {
                RuleEnforcementBadge(enforcement: RuleEnforcement.advisory)
            }

            AppTabBar(
                items: [
                    .init(
                        id: Source.running.rawValue,
                        title: LocalizedStringKey(Source.running.title),
                        icon: Source.running.icon),
                    .init(
                        id: Source.applications.rawValue,
                        title: LocalizedStringKey(Source.applications.title),
                        icon: Source.applications.icon),
                    .init(
                        id: Source.custom.rawValue,
                        title: LocalizedStringKey(Source.custom.title),
                        icon: Source.custom.icon),
                ],
                selection: Binding(
                    get: { source.rawValue },
                    set: { source = Source(rawValue: $0) ?? source }))

            if source == .custom {
                Picker("Match", selection: $scope) {
                    ForEach(BlockRuleScope.allCases) { scope in
                        Text(scope.title).tag(scope)
                    }
                }
                .pickerStyle(.menu)
                TextField("Value", text: $value)
                    .textFieldStyle(.roundedBorder)
                Text(scope.hint)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                targetList
            }

            TextField("Note (optional)", text: $note)
                .textFieldStyle(.roundedBorder)

            rulePreview

            if let applyError {
                ToolkitErrorBanner(message: applyError)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isEditing ? LocalizedStringKey("Save") : LocalizedStringKey("Add rule")) {
                    let rule = ConnectionBlockRule(
                        id: ruleID ?? UUID(), scope: scope, value: trimmed,
                        note: note.isEmpty ? nil : note, createdAt: createdAt,
                        isEnabled: isEnabled)
                    if let error = onSave(rule) {
                        applyError = error
                    } else {
                        applyError = nil
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty)
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact)
        .task {
            #if DEBUG
                if DemoData.isEnabled {
                    isLoadingTargets = false
                    return
                }
            #endif
            await loadTargets()
        }
    }

    private var targetList: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            AppSearchField(
                placeholder: source == .running
                    ? "Search running processes" : "Search installed apps",
                text: $search)
            Group {
                if isLoadingTargets {
                    HStack(spacing: DesignToken.Spacing.tight) {
                        ProgressView().controlSize(.small)
                        Text("Loading…")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                } else if filteredTargets.isEmpty {
                    VStack(spacing: DesignToken.Spacing.tight) {
                        Image(systemName: "questionmark.circle")
                            .font(Theme.Typography.leadingGlyph)
                            .foregroundColor(.secondary)
                        Text("Nothing matches")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(filteredTargets) { target in
                                targetRow(target)
                            }
                        }
                    }
                    .frame(height: 200)
                    .background(
                        RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                            .fill(Theme.Surface.panel)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                            .stroke(
                                Color.secondary.opacity(DesignToken.Toolbar.strokeOpacity),
                                lineWidth: DesignToken.Stroke.hairline)
                    )
                }
            }
        }
    }

    private func targetRow(_ target: RuleTarget) -> some View {
        let isSelected =
            scope == target.scope
            && value.compare(target.value, options: .caseInsensitive) == .orderedSame
        return AppListRow(
            title: target.name,
            subtitle: target.detail,
            trailingText: target.scope.title,
            isSelected: isSelected,
            help: target.detail
        ) {
            scope = target.scope
            value = target.value
        }
    }

    private func loadTargets() async {
        isLoadingTargets = true
        let applications = await Task.detached(priority: .userInitiated) {
            RuleTargetCatalog.installedApplications()
        }.value
        let connections =
            (try? await OpenConnectionsService.fetch(
                includeListeners: false, includeUDP: true)) ?? []
        targets = RuleTargetCatalog.targets(
            running: RuleTargetCatalog.runningProcesses(connections: connections),
            applications: applications)
        isLoadingTargets = false
    }
}
