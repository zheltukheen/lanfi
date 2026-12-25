import AppKit
import SwiftUI
import LanFiCore

struct PortScanToolView: View {
    @ObservedObject var model: PortScanToolModel

    private func portColumns(suffix: String) -> [AppTableColumn<PortScanResult>] {
        [
            AppTableColumn(
                id: "port", title: "Port", minWidth: 76,
                value: { .number(Int($0.port)) }
            ) { result in
                Text("\(result.port)/\(suffix)")
                    .font(.caption.monospacedDigit())
            },
            AppTableColumn(
                id: "service", title: "Service", minWidth: 90,
                value: { .text($0.service) }
            ) { result in
                Text(result.service ?? "—")
                    .font(.caption)
            },
            AppTableColumn(
                id: "state", title: "State", minWidth: 80,
                value: { .text($0.state.label) }
            ) { result in
                HStack(spacing: DesignToken.Spacing.tight) {
                    ToolkitStateDot(state: result.state)
                    Text(result.state.label)
                        .font(.caption)
                }
            },
            AppTableColumn(
                id: "response", title: "Response", minWidth: 80,
                value: { .number($0.responseMilliseconds) }
            ) { result in
                Text(ToolkitFormat.milliseconds(result.responseMilliseconds))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "detail", title: "Detail", minWidth: 160,
                value: { .text($0.detail) }
            ) { result in
                Text(result.detail ?? "")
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
                if !model.results.isEmpty {
                    summary
                    HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                        resultsTable
                        inspector
                            .frame(width: 230)
                    }
                    if !model.udpResults.isEmpty {
                        udpTable
                    }
                } else if !model.isRunning {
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
                        text: $model.host, maxWidth: 190, isRunning: model.isRunning,
                        onSubmit: { model.run() })
                    TextField("21-23,80,443", text: $model.portSpec)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 220, maxWidth: 380)
                        .layoutPriority(1)
                    Menu("Presets") {
                        ForEach(PortPreset.allCases) { preset in
                            Button(preset.title) { model.applyPreset(preset) }
                        }
                    }
                    .appMenuStyle()
                    Spacer()
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Scan", tone: .primary) { model.run() }
                    }
                    StatusPill(text: statusText, tone: statusTone)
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
                    Toggle("Detect service versions", isOn: $model.detectServices)
                        .font(.caption)
                    Toggle("Also UDP (10 ports)", isOn: $model.includeUDP)
                        .font(.caption)
                    Spacer()
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(model.results.isEmpty)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.results.isEmpty)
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

    private var statusText: String {
        if model.isRunning {
            if model.totalPorts > 0 {
                return String(
                    format: String(localized: "Scanning %lld/%lld"),
                    model.results.count, model.totalPorts)
            }
            return String(localized: "Scanning…")
        }
        guard !model.results.isEmpty else { return String(localized: "Ready") }
        return String(
            format: String(localized: "%lld/%lld open"), model.openCount,
            max(model.results.count, 1))
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        guard !model.results.isEmpty else { return .neutral }
        return model.openCount > 0 ? .good : .warning
    }

    private var summary: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(title: "Open port", value: "\(model.openCount)", tint: AppPalette.ok)
                    ToolkitMetric(title: "Closed", value: "\(model.closedCount)", tint: AppPalette.danger)
                    ToolkitMetric(title: "Filtered", value: "\(model.filteredCount)", tint: AppPalette.warning)
                    ToolkitMetric(title: "Scanned", value: "\(model.results.count)")
                    ToolkitMetric(title: "Host", value: model.host)
                }
                if model.results.count > 5, model.openCount == model.results.count {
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
                    SectionLabel("Ports")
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
                    columns: portColumns(suffix: "tcp"), rows: model.results,
                    initialKey: "port"
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        model.results.count, row: 28, header: 42, minimum: 220,
                        maximum: 560))
            }
        }
    }

    private var inspector: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Open port")
                if model.openCount == 0 {
                    Text("No open ports in this scan.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(model.results.filter { $0.state == .open }) { result in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(result.port)/tcp")
                                .font(.caption.monospacedDigit().weight(.semibold))
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(result.service ?? "")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                if let detail = result.detail {
                                    Text(detail)
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Text(ToolkitFormat.milliseconds(result.responseMilliseconds))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Divider()
                Text("A closed port answered with a refusal; a filtered port did not answer before the timeout.")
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
                    columns: portColumns(suffix: "udp"), rows: model.udpResults,
                    initialKey: "port"
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        model.udpResults.count, row: 28, header: 42, minimum: 170,
                        maximum: 320))
            }
        }
    }

    private func copy() {
        var lines = ["LanFi port scan \(model.host)", ""]
        for result in model.results {
            lines.append(
                "\(result.port)/tcp\t\(result.service ?? "-")\t\(result.state.rawValue)\t\(ToolkitFormat.milliseconds(result.responseMilliseconds))"
            )
        }
        Clipboard.copy(lines: lines)
    }
}
