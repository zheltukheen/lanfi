import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LanFiCore

/// Reads a HAR archive produced elsewhere (browser DevTools, Proxyman,
/// Charles, Rockxy) and turns it into insights: slowest requests, failures,
/// bytes per host, timing phases and a shareable report. LanFi never proxies
/// or decrypts traffic itself.
struct HTTPTrafficToolView: View {
    @ObservedObject var model: HTTPTrafficToolModel
    @StateObject private var descriptions = ServiceDescriptionResolver.shared

    private var presentation: HTTPTrafficPresentation {
        HTTPTrafficPresentation(
            traffic: model.traffic, fileName: model.fileName, isLoading: model.isLoading,
            errorMessage: model.errorMessage, search: model.search, hostFilter: model.hostFilter,
            statusFilter: model.statusFilter, redactExports: model.redactExports,
            selectedEntryID: model.selectedEntryID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if model.isLoading {
                    // The loading status keeps the same zone and shape as the
                    // result status below the controls, next to the action.
                    ToolkitStatusLine(
                        text: String(localized: "Reading the HAR archive…"),
                        tone: .running, isRunning: true)
                } else if let traffic = model.traffic, let insights = model.insights {
                    metrics(insights)
                    if traffic.entries.isEmpty {
                        ToolkitEmptyState(
                            icon: "tray",
                            title: "Nothing captured",
                            message: "This HAR archive has no requests."
                        )
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                                requestTable
                                inspectorColumn
                                    .frame(width: 380)
                            }
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                                requestTable
                                inspectorColumn
                            }
                        }
                        hostBreakdown(insights)
                    }
                } else {
                    ToolkitEmptyState(
                        icon: "list.bullet.rectangle.portrait",
                        title: "Analyze HTTP traffic",
                        message:
                            "Export a HAR file from Safari or Chrome DevTools, Proxyman, Charles or Rockxy, then open it here. LanFi analyzes the recording; it does not proxy or decrypt traffic itself."
                    )
                }
            }
            .appContentPadding()
        }
    }

    // MARK: - Controls

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    AppButton("Open HAR…", tone: .primary) { open() }
                    Text(presentation.fileNameText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: DesignToken.Spacing.small)
                    Text(presentation.scopeText)
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.traffic == nil)
                }
                HStack(spacing: DesignToken.Spacing.compact) {
                    Text(presentation.exportScopeText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: DesignToken.Spacing.small)
                    redactToggle
                    AppButton(
                        model.isFiltered ? "Markdown Report (filtered)…" : "Markdown Report…",
                        isEnabled: model.traffic != nil && !model.isLoading
                            && !model.entries.isEmpty
                    ) {
                        exportMarkdown()
                    }
                    AppButton(
                        model.isFiltered ? "CSV (filtered)…" : "CSV…",
                        isEnabled: model.traffic != nil && !model.isLoading
                            && !model.entries.isEmpty
                    ) { exportCSV() }
                }
                Text(presentation.redactionText)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // Search, status and host stay in one filter block.
                ViewThatFits(in: .horizontal) {
                    filterRowWide
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                        searchField
                        HStack(spacing: DesignToken.Spacing.compact) {
                            statusPicker
                            hostPicker
                        }
                    }
                }
            }
        }
    }

    private var filterRowWide: some View {
        HStack(spacing: DesignToken.Spacing.compact) {
            searchField
                .frame(maxWidth: 280)
            statusPicker
            hostPicker
            Spacer(minLength: DesignToken.Spacing.small)
        }
    }

    private var searchField: some View {
        TextField("Filter URL, method or MIME type", text: $model.search)
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 160, maxWidth: .infinity)
    }

    private var statusPicker: some View {
        Picker("Status", selection: $model.statusFilter) {
            ForEach(HARStatusFilter.allCases) { filter in
                Text(filter.title).tag(filter)
            }
        }
        .labelsHidden()
        .frame(width: DesignToken.Layout.controlWidthWide)
    }

    private var hostPicker: some View {
        Picker("Host", selection: $model.hostFilter) {
            Text("All hosts").tag("")
            ForEach(model.hosts, id: \.self) { host in
                Text(host).tag(host)
            }
        }
        .labelsHidden()
        .frame(width: DesignToken.Layout.controlWidthWide)
    }

    private var redactToggle: some View {
        Toggle("Redact credentials", isOn: $model.redactExports)
            .toggleStyle(.checkbox)
            .help(
                "Masks Authorization, cookie and token values in exports, the inspector and copied cURL commands. The loaded capture is unchanged."
            )
    }

    // MARK: - Metrics

    private func metrics(_ insights: HARInsights) -> some View {
        ToolkitCard {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 105), spacing: DesignToken.Spacing.card)],
                alignment: .leading,
                spacing: DesignToken.Spacing.compact
            ) {
                ToolkitMetric(title: "Requests", value: "\(insights.requestCount)")
                ToolkitMetric(
                    title: "Failures", value: "\(insights.failureCount)",
                    tint: insights.failureCount > 0 ? AppPalette.danger : .primary)
                ToolkitMetric(
                    title: "Transferred", value: HARTrafficAnalyzer.bytes(insights.transferBytes))
                ToolkitMetric(title: "Average", value: presentation.averageText)
                ToolkitMetric(title: "p95", value: presentation.p95Text)
                ToolkitMetric(title: "Cached", value: "\(insights.cachedCount)")
                ToolkitMetric(title: "Slowest phase", value: presentation.slowestPhaseText)
            }
        }
    }

    // MARK: - Requests

    private var requestTable: some View {
        ToolkitCard(padding: 0) {
            AppTable(
                columns: [
                    AppTableColumn(
                        id: "status", title: "Status", minWidth: 56,
                        value: { .number($0.response.status) }
                    ) { entry in
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(entry.statusLabel)
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundColor(statusColor(entry))
                            Text(HARStatusClass(entry).title)
                                .font(.caption2)
                                .foregroundColor(.primary)
                        }
                    },
                    AppTableColumn(
                        id: "method", title: "Method", minWidth: 64,
                        value: { .text($0.request.method) }
                    ) { entry in
                        Text(entry.request.method)
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                    },
                    AppTableColumn(
                        id: "host", title: "Host", minWidth: 120,
                        value: { .text($0.host) }
                    ) { entry in
                        Text(entry.host).lineLimit(1)
                    },
                    AppTableColumn(
                        id: "service", title: "Service", minWidth: 110,
                        value: { .text(descriptions.description(forDomain: $0.host).title) }
                    ) { entry in
                        let description = descriptions.description(forDomain: entry.host)
                        Text(description.title)
                            .font(.caption2)
                            .lineLimit(1)
                            .foregroundColor(
                                description.source == .unknown ? .secondary : .primary
                            )
                            .help("\(description.category) · \(entry.host)")
                    },
                    AppTableColumn(
                        id: "path", title: "Path", minWidth: 160,
                        value: { .text($0.path) }
                    ) { entry in
                        Text(entry.path).lineLimit(1).help(entry.request.url)
                    },
                    AppTableColumn(
                        id: "type", title: "Type", minWidth: 110,
                        value: { .text($0.response.mimeType) }
                    ) { entry in
                        Text(entry.response.mimeType).lineLimit(1)
                    },
                    AppTableColumn(
                        id: "size", title: "Size", minWidth: 70,
                        value: { .number(Double($0.sizeBytes)) }
                    ) { entry in
                        Text(HARTrafficAnalyzer.bytes(entry.sizeBytes))
                    },
                    AppTableColumn(
                        id: "time", title: "Time", minWidth: 70,
                        value: { .number($0.duration) }
                    ) { entry in
                        Text(entry.durationLabel)
                    },
                ],
                rows: model.entries, initialKey: "time",
                selection: $model.selectedEntryID
            )
            .frame(minWidth: 520, minHeight: 320)
        }
    }

    private var inspectorColumn: some View {
        Group {
            if let entry = presentation.selectedEntry {
                inspector(entry)
            } else {
                ToolkitCard {
                    VStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: "sidebar.right")
                            .font(Theme.Typography.emptyStateIconSmall)
                            .foregroundColor(DesignToken.Surface.emptyStateGlyph)
                        Text("Select a request")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 240)
                }
            }
        }
        .frame(minWidth: 320, maxWidth: .infinity, alignment: .topLeading)
    }

    private func inspector(_ entry: HAREntry) -> some View {
        ToolkitCard {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text("\(entry.request.method) \(entry.statusLabel)")
                                .font(Theme.Typography.cardTitle)
                                .foregroundColor(statusColor(entry))
                            Text(HARStatusClass(entry).title)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                            AppButton("Copy cURL", tone: .quiet) { copyCurl(entry) }
                            Text(presentation.redactionBadge)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(entry.request.url)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    serviceRow(entry.host)
                    Text(
                        "\(HARTrafficAnalyzer.bytes(entry.sizeBytes)) transferred · "
                            + "\(HARTrafficAnalyzer.bytes(entry.response.content.size)) uncompressed"
                            + (entry.isFromCache ? " · from cache" : "")
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    if let server = entry.serverIP, !server.isEmpty {
                        Text(serverLine(server, connection: entry.connection))
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }

                    Divider()
                    SectionLabel("Timings")
                    let timingRows = HTTPTrafficPresentation.timingRows(for: entry)
                    let maxMilliseconds = HTTPTrafficPresentation.maxRecordedMilliseconds(
                        in: timingRows)
                    Text(
                        verbatim: String(
                            format: String(
                                localized: "Total time: %@ · timings come from the archive"),
                            HTTPTrafficPresentation.totalTimingText(for: entry))
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    ForEach(timingRows) { row in
                        timingRow(row, maxMilliseconds: maxMilliseconds)
                    }

                    if !entry.request.query.isEmpty {
                        Divider()
                        SectionLabel("Query")
                        let query =
                            model.redactExports
                            ? HARRedaction.query(entry.request.query) : entry.request.query
                        ForEach(query, id: \.self) { item in
                            Text("\(item.name) = \(item.value)")
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Divider()
                    SectionLabel("Request headers")
                    requestHeaders(model.headers(for: entry.request.headers))
                    if let body = entry.request.postData?.text, !body.isEmpty {
                        SectionLabel("Request body")
                        Text(model.redactExports ? HARRedaction.body(body) : body)
                            .font(.caption2.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Divider()
                    SectionLabel("Response headers")
                    requestHeaders(model.headers(for: entry.response.headers))
                }
            }
            .frame(maxHeight: 420)
        }
    }

    /// P3.10: plain-language description next to the raw host, which stays one
    /// click away. An unknown host can ask the on-device model when it is on.
    private func serviceRow(_ host: String) -> some View {
        let description = descriptions.description(forDomain: host)
        return HStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: "questionmark.circle")
                .foregroundColor(description.source == .unknown ? .secondary : AppPalette.info)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(description.title).font(.caption)
                Text("\(description.category) · \(host)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            if description.source == .unknown, descriptions.canGenerate(domain: host) {
                AppButton(
                    "Describe", tone: .quiet,
                    isBusy: descriptions.pending.contains(host),
                    isEnabled: !descriptions.pending.contains(host)
                ) {
                    Task { await descriptions.generate(domain: host) }
                }
            }
            AppButton("Copy host", tone: .quiet) { copyText(host) }
        }
    }

    private func copyText(_ text: String) {
        Clipboard.copy(text)
    }

    private func timingRow(_ row: HARTimingRow, maxMilliseconds: Double) -> some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Text(row.name)
                .font(.caption2)
                .foregroundColor(.secondary)
                .frame(width: 58, alignment: .leading)
            if let fraction = row.barFraction(maxMilliseconds: maxMilliseconds) {
                Capsule()
                    .fill(Color.accentColor.opacity(0.7))
                    .frame(width: max(2, CGFloat(fraction) * 120), height: 5)
            } else {
                Text("not recorded")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .frame(width: 120, alignment: .leading)
            }
            Text(row.valueText)
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
        }
    }

    private func requestHeaders(_ headers: [HARHeader]) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            if headers.isEmpty {
                Text("None")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            ForEach(Array(headers.enumerated()), id: \.offset) { item in
                Text("\(item.element.name): \(item.element.value)")
                    .font(.caption2.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Hosts

    private func hostBreakdown(_ insights: HARInsights) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Top hosts")
                    Spacer()
                    Text("\(insights.hosts.count) hosts")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                ForEach(insights.hosts.prefix(8)) { host in
                    HStack(spacing: DesignToken.Spacing.compact) {
                        Text(host.host)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                        Spacer()
                        Text("\(host.requests) req")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        if host.failures > 0 {
                            Text("\(host.failures) failed")
                                .font(.caption2)
                                .foregroundColor(AppPalette.danger)
                        }
                        Text(HARTrafficAnalyzer.bytes(host.bytes))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .frame(width: 74, alignment: .trailing)
                        Text(host.timedRequests > 0 ? HAREntry.milliseconds(host.averageMilliseconds) : "—")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .frame(width: 62, alignment: .trailing)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func serverLine(_ server: String, connection: String?) -> String {
        guard let connection, !connection.isEmpty else { return "Server \(server)" }
        return "Server \(server) · \(connection)"
    }

    private func statusColor(_ entry: HAREntry) -> Color {
        if entry.response.status == 0 || entry.response.status >= 500 { return AppPalette.danger }
        if entry.response.status >= 400 { return AppPalette.warning }
        if entry.isRedirect { return .secondary }
        return AppPalette.ok
    }

    private func open() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Open HAR archive")
        panel.allowedContentTypes = [
            UTType(filenameExtension: "har") ?? .json,
            UTType(filenameExtension: "json") ?? .json,
        ]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.load(url)
    }

    private func exportMarkdown() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LanFi-HTTP-Report.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.markdownReport().write(to: url, atomically: true, encoding: .utf8)
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LanFi-HTTP-Traffic.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.csv().write(to: url, atomically: true, encoding: .utf8)
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func copyCurl(_ entry: HAREntry) {
        Clipboard.copy(model.curl(for: entry))
    }
}
