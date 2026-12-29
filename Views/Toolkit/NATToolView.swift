import AppKit
import SwiftUI

/// P4.4: what the router does to this Mac's UDP packets, measured with two
/// public STUN servers from one socket.
struct NATToolView: View {
    @ObservedObject var model: NATToolModel
    @State private var selectedProbeID: String?

    private var presentation: NATReportPresentation {
        NATReportPresentation(
            report: model.report, isRunning: model.isRunning, errorMessage: model.errorMessage,
            selectedProbeID: selectedProbeID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let report = model.report {
                    verdictCard(report)
                    probeTable(report)
                } else if !model.isRunning, model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "network",
                        title: "Check the router",
                        message:
                            "Sends STUN binding requests to two public servers from one socket and reports the mapping the router gives this Mac."
                    )
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.small) {
                TextField("stun.l.google.com:19302", text: $model.server)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
                    .onSubmit { model.run() }
                AppButton("Run test", tone: .primary, isBusy: model.isRunning) {
                    model.run()
                }
                AppButton("Copy", tone: .secondary) { model.copy() }
                    .disabled(model.report == nil)
                AppButton("Clear", tone: .quiet) { model.clear() }
                    .disabled(model.report == nil && model.errorMessage == nil)
                Spacer(minLength: 0)
            }
        }
    }

    private func verdictCard(_ report: NATReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Result")
                    Spacer()
                    StatusPill(text: presentation.verdictTitle, tone: tone(for: report.verdict))
                }
                Text(presentation.verdictDetail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DesignToken.Spacing.small) {
                    Text(presentation.coverageText)
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                    StatusPill(
                        text: coverageLabel(presentation.coverage),
                        tone: coverageTone(presentation.coverage))
                }
                Text(presentation.coverageNote)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 170), spacing: DesignToken.Spacing.section)
                    ],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.small
                ) {
                    fact("Local address", report.localEndpoint.label)
                    fact("External address", presentation.externalEndpointText)
                    fact("Mapping", presentation.mappingText)
                    fact("Filtering", presentation.filteringText)
                    fact("Port preserved", presentation.portPreservedText)
                }
                Divider()
                Text(presentation.filteringNote)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(presentation.observationNote)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func probeTable(_ report: NATReport) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel("Probes")
                    .padding(.horizontal, DesignToken.Spacing.card)
                    .padding(.top, DesignToken.Spacing.medium)
                    .padding(.bottom, DesignToken.Spacing.tight)
                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "server", title: String(localized: "Server"), minWidth: 220,
                            value: { .text($0.probe.server.label) }
                        ) { row in
                            Text(row.probe.server.label)
                                .font(.caption.monospaced())
                        },
                        AppTableColumn(
                            id: "mapped", title: String(localized: "Mapped to"), minWidth: 220,
                            value: { .text($0.probe.answerText) }
                        ) { row in
                            Text(row.probe.answerText)
                                .font(.caption.monospaced())
                                .foregroundColor(row.probe.failure == nil ? .primary : .secondary)
                        },
                        AppTableColumn(
                            id: "time", title: String(localized: "Time"), minWidth: 70,
                            value: { .number($0.probe.milliseconds ?? 0) }
                        ) { row in
                            Text(row.probe.milliseconds.map { "\($0) ms" } ?? "—")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                    ],
                    rows: presentation.probeRows,
                    initialKey: "server",
                    selection: Binding(
                        get: { presentation.selectedRowID },
                        set: { selectedProbeID = $0 }),
                    rowMenu: { row in
                        Button("Copy") {
                            Clipboard.copy(
                                NATReportPresentation.copyText(
                                    report: report, selectedProbeID: row.id, scope: .selected(row.id)))
                        }
                    }
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        presentation.probeRows.count, row: 26, header: 40))
            }
        }
    }

    private func fact(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.monospacedDigit().weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func tone(for verdict: NATVerdict) -> StatusTone {
        switch verdict {
        case .direct, .cone: return .good
        case .symmetric: return .warning
        case .blocked: return .bad
        case .unknown: return .neutral
        }
    }

    private func coverageLabel(_ coverage: NATReportCoverage?) -> String {
        switch coverage {
        case .complete: return String(localized: "Complete")
        case .partial: return String(localized: "Partial result")
        case .unavailable: return String(localized: "Unavailable")
        case nil: return String(localized: "Unknown")
        }
    }

    private func coverageTone(_ coverage: NATReportCoverage?) -> StatusTone {
        switch coverage {
        case .complete: return .good
        case .partial: return .warning
        case .unavailable: return .bad
        case nil: return .neutral
        }
    }
}
