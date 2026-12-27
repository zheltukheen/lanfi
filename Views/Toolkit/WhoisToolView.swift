import AppKit
import SwiftUI
import LanFiCore

struct WhoisToolView: View {
    @ObservedObject var model: WhoisToolModel
    /// False when the merged Whois & GeoIP screen owns the query field and the
    /// scroll view; the results are then stacked into its page.
    var showsControls = true

    var body: some View {
        if showsControls {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    controls
                    results
                }
                .appContentPadding()
            }
        } else {
            results
        }
    }

    @ViewBuilder
    private var results: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            if let error = model.errorMessage {
                ToolkitErrorBanner(message: error)
            }
            if let report = model.report {
                resultHeader(report)
                details(report)
                events(report)
                if !WhoisRecordPresentation.longLines(for: report).isEmpty {
                    longValueDetails(report)
                }
            } else if !model.isRunning, showsControls {
                ToolkitEmptyState(
                    icon: "doc.text.magnifyingglass",
                    title: "Look up a domain",
                    message:
                        "Reads the registration over RDAP: registrar, statuses, dates, nameservers and events. No Terminal."
                )
            }
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.compact) {
                ToolTargetField(
                    text: $model.query, placeholder: "Domain or IP",
                    isRunning: model.isRunning, onSubmit: { model.run() }
                )
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 300)
                AppButton("Look Up", tone: .primary) { model.run() }
                    .disabled(model.isRunning)
                AppButton("Copy", tone: .secondary) { copy() }
                    .disabled(model.report == nil)
                AppButton("Clear", tone: .quiet) { model.clear() }
                    .disabled(model.report == nil)
                Spacer()
                StatusPill(text: statusText, tone: statusTone)
            }
        }
    }

    private var statusText: String {
        if model.isRunning { return String(localized: "Looking up…") }
        guard let report = model.report else { return String(localized: "Ready") }
        return String(
            format: String(localized: "%lld statuses"), report.statuses.count)
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        return model.report == nil ? .neutral : .good
    }

    private func resultHeader(_ report: WhoisReport) -> some View {
        ResultHeader(
            title: Text(verbatim: report.name),
            details: {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                    if let registrar = report.registrar {
                        Label(registrar, systemImage: "building.2")
                            .font(Theme.Typography.bodyText)
                    }
                    if let handle = report.handle {
                        Text("Handle: \(handle)")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }
                    if !report.statuses.isEmpty {
                        HStack(spacing: DesignToken.Spacing.tight) {
                            ForEach(report.statuses, id: \.self) { status in
                                AppBadge(text: status, color: AppPalette.warning)
                            }
                        }
                    }
                }
            },
            trailing: {
                HStack(spacing: DesignToken.Spacing.small) {
                    Button("Copy") { copy() }
                        .buttonStyle(.link)
                        .font(.caption)
                    Text(report.objectType.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }
        )
    }

    private func details(_ report: WhoisReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Dates")
                InspectorRow("Registered", date: report.registrationDate)
                InspectorRow("Expires", date: report.expirationDate)
                InspectorRow("Last changed", date: report.lastChangedDate)
                Divider()
                LabeledContent("Source", value: model.resultSource)
                LabeledContent(
                    "Checked",
                    value: model.checkedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—"
                )
                Divider()
                SectionLabel("Nameservers")
                if report.nameservers.isEmpty {
                    Text("None reported")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(report.nameservers, id: \.self) { nameserver in
                        Text(nameserver)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func events(_ report: WhoisReport) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Events")
                    Spacer()
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)
                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "event", title: "Event", minWidth: 180,
                            value: { .text($0.action) }
                        ) { event in
                            Text(event.action)
                                .font(.caption)
                                .help(event.action)
                                .lineLimit(2)
                        },
                        AppTableColumn(
                            id: "date", title: "Date", minWidth: 120,
                            value: { .number($0.date?.timeIntervalSince1970) }
                        ) { event in
                            Text(
                                event.date.map {
                                    $0.formatted(date: .abbreviated, time: .omitted)
                                } ?? "—"
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                        },
                    ],
                    rows: report.events, initialKey: "date"
                )
                .frame(height: min(CGFloat(report.events.count) * 26 + 40, 260))
            }
        }
    }

    /// Long registration fields and event names stay available without loss.
    private func longValueDetails(_ report: WhoisReport) -> some View {
        let lines = WhoisRecordPresentation.longLines(for: report)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Details")
                ForEach(lines, id: \.self) { line in
                    Text(verbatim: line)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func copy() {
        guard let report = model.report else { return }
        let document = WhoisGeoIPCopy.whois(
            report: report, source: model.resultSource, checkedAt: model.checkedAt)
        Clipboard.copy(document.text)
    }
}
