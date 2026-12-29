import AppKit
import SwiftUI
import LanFiCore

struct PortScanToolView: View {
    @ObservedObject var model: PortScanToolModel
    @State private var selectedID: String?

    private var presentation: PortScanPresentation {
        PortScanPresentation(
            host: model.host, portSpec: model.portSpec, tcpResults: model.results,
            udpResults: model.udpResults, isRunning: model.isRunning,
            totalPorts: model.totalPorts, errorMessage: model.errorMessage,
            selectedID: selectedID)
    }

    private func portColumns(transport: PortProtocol) -> [AppTableColumn<PortScanRow>] {
        [
            AppTableColumn(
                id: "port", title: "Port", minWidth: 76,
                value: { .number(Int($0.result.port)) }
            ) { row in
                Text(row.portLabel)
                    .font(.caption.monospacedDigit())
            },
            AppTableColumn(
                id: "protocol", title: "Protocol", minWidth: 70,
                value: { .text($0.transport.title) }
            ) { row in
                Text(row.transport.title)
                    .font(.caption.monospaced())
            },
            AppTableColumn(
                id: "service", title: "Service", minWidth: 90,
                value: { .text($0.serviceText) }
            ) { row in
                Text(row.serviceText)
                    .font(.caption)
            },
            AppTableColumn(
                id: "state", title: "State", minWidth: 80,
                value: { .text($0.stateName) }
            ) { row in
                HStack(spacing: DesignToken.Spacing.tight) {
                    ToolkitStateDot(state: row.result.state)
                    Text(row.stateName)
                        .font(.caption)
                }
            },
            AppTableColumn(
                id: "response", title: "Response", minWidth: 80,
                value: { .number($0.result.responseMilliseconds) }
            ) { row in
                Text(row.responseText)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "detail", title: "Detail", minWidth: 160,
                value: { .text($0.detailText) }
            ) { row in
                Text(row.detailText)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            },
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if !model.results.isEmpty || !model.udpResults.isEmpty {
                    summary
                    HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                        resultsTable
                        inspector
                            .frame(width: 230)
                    }
                    if !model.udpResults.isEmpty {
                        udpTable
                    }
                } else if !model.isRunning, model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "square.grid.3x3",
                        title: "Check open ports",
                        message:
                            "TCP connect scan with a bounded number of concurrent probes. Open, closed and filtered states are reported separately."
                    )
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, maxWidth: 220, isRunning: model.isRunning,
                        onSubmit: { model.run() })
                    TextField("21-23,80,443", text: $model.portSpec)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 140, maxWidth: 380)
                        .layoutPriority(1)
                    Menu("Presets") {
                        ForEach(PortPreset.allCases) { preset in
                            Button(preset.title) { model.applyPreset(preset) }
                        }
                    }
                    .appMenuStyle()
                }
                HStack(spacing: DesignToken.Spacing.compact) {
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Scan", tone: .primary) { model.run() }
                    }
                    StatusPill(text: presentation.statusText, tone: statusTone)
                    Spacer(minLength: 0)
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(presentation.visibleRows.isEmpty)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(presentation.visibleRows.isEmpty)
                }
                if model.isRunning, model.totalPorts > 0 {
                    ProgressView(
                        value: Double(model.results.count),
                        total: Double(max(model.totalPorts, 1))
                    )
                    .progressViewStyle(.linear)
                    .controlSize(.small)
                }
                HStack(spacing: DesignToken.Spacing.card) {
                    Stepper(value: $model.timeout, in: 0.5...10, step: 0.5) {
                        Text(
                            String(
                                format: String(localized: "Timeout: %.1f s"), model.timeout)
                        )
                        .font(.caption)
                    }
                    .fixedSize()
                    Stepper(value: $model.concurrency, in: 1...64) {
                        Text(
                            String(
                                format: String(localized: "Concurrent: %lld"),
                                model.concurrency)
                        )
                        .font(.caption)
                    }
                    .fixedSize()
                    Spacer(minLength: 0)
                }
                HStack(spacing: DesignToken.Spacing.card) {
                    Toggle("Detect service versions", isOn: $model.detectServices)
                        .font(.caption)
                    Toggle("Also UDP (10 ports)", isOn: $model.includeUDP)
                        .font(.caption)
                    Spacer(minLength: 0)
                }
                Text(
                    model.includeUDP
                        ? String(localized: "TCP + UDP probes · no administrator rights")
                        : String(localized: "TCP connect only · no administrator rights")
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private var statusTone: StatusTone {
        switch presentation.phase {
        case .empty: return .neutral
        case .loading, .partial: return .running
        case .failed: return .bad
        case .complete: return presentation.openCount > 0 ? .good : .warning
        }
    }

    private var summary: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(
                        title: "Open port", value: "\(presentation.openCount)",
                        tint: AppPalette.ok)
                    ToolkitMetric(
                        title: "Closed", value: "\(presentation.closedCount)",
                        tint: AppPalette.danger)
                    ToolkitMetric(
                        title: "Filtered", value: "\(presentation.filteredCount)",
                        tint: AppPalette.warning)
                    ToolkitMetric(
                        title: "Scanned", value: "\(model.results.count)")
                    ToolkitMetric(title: "Host", value: model.host)
                }
                if presentation.warnsEveryPortOpen {
                    Label(
                        "Every probed port accepted a connection. A transparent proxy or captive portal may be intercepting traffic.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                }
            }
        }
    }

    private var resultsTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("TCP")
                    Spacer()
                    Text(model.portSpec)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: portColumns(transport: .tcp),
                    rows: presentation.tcpRows,
                    initialKey: "port",
                    selection: Binding(
                        get: { presentation.selectedRowID },
                        set: { selectedID = $0 }),
                    rowMenu: { row in
                        Button("Copy") {
                            Clipboard.copy(
                                PortScanPresentation.copyText(
                                    host: presentation.host, rows: presentation.visibleRows,
                                    selectedID: row.id, scope: .selected(row.id)))
                        }
                    }
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        presentation.tcpRows.count, row: 28, header: 42, minimum: 220,
                        maximum: 560))
            }
        }
    }

    private var inspector: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Selected port")
                if let row = presentation.selectedRow {
                    Text(row.portLabel)
                        .font(.caption.monospacedDigit().weight(.semibold))
                    InspectorRow("Protocol", row.transport.title)
                    InspectorRow("Service", row.serviceText)
                    InspectorRow("State", row.stateName)
                    InspectorRow("Response", row.responseText)
                    if !row.detailText.isEmpty {
                        Text("Detail")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(row.detailText)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                } else {
                    Text("Select a row to inspect its details.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                Text(
                    "A closed port answered with a refusal; a filtered port did not answer before the timeout."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                Text(
                    "A transparent proxy can accept every connection; this scan reports the TCP handshake, not the service behind it."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private var udpTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("UDP")
                    Spacer()
                    Text("Best-effort: no response = open|filtered")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)
                AppTable(
                    columns: portColumns(transport: .udp),
                    rows: presentation.udpRows,
                    initialKey: "port",
                    selection: Binding(
                        get: { presentation.selectedRowID },
                        set: { selectedID = $0 }),
                    rowMenu: { row in
                        Button("Copy") {
                            Clipboard.copy(
                                PortScanPresentation.copyText(
                                    host: presentation.host, rows: presentation.visibleRows,
                                    selectedID: row.id, scope: .selected(row.id)))
                        }
                    }
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        presentation.udpRows.count, row: 28, header: 42, minimum: 170,
                        maximum: 320))
            }
        }
    }

    private func copy() {
        Clipboard.copy(presentation.copyText)
    }
}
