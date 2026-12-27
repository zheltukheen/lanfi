import SwiftUI
import LanFiCore

struct DNSPropagationToolView: View {
    @ObservedObject var model: DNSPropagationToolModel
    /// Embedded in the DNS tab: no second scroll view or page padding.
    var embedded = false

    var body: some View {
        if embedded {
            content
        } else {
            ScrollView { content.appContentPadding() }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
            controls
            if let error = model.errorMessage {
                ToolkitErrorBanner(message: error)
            }
            if !model.results.isEmpty {
                summary
                resultsTable
                if model.results.contains(where: isDetailed) {
                    detailsCard
                }
            } else if !model.isRunning, model.errorMessage == nil {
                ToolkitEmptyState(
                    icon: "globe",
                    title: "Check DNS propagation",
                    message:
                        "Asks six public resolvers for the same record and shows whether they agree. Useful after changing DNS."
                )
            }
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, placeholder: "Domain", maxWidth: 220,
                        isRunning: model.isRunning, onSubmit: { model.run() })
                    Picker("Type", selection: $model.type) {
                        ForEach(DNSRecordType.allCases) { type in
                            Text(type.label).tag(type)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 95)
                    TextField("Expected value (optional)", text: $model.expected)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                    Spacer()
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Check", tone: .primary) { model.run() }
                    }
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(model.results.isEmpty)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.results.isEmpty && model.errorMessage == nil)
                }
                if model.isRunning {
                    HStack(spacing: DesignToken.Spacing.compact) {
                        ProgressView(value: model.progress.fraction)
                            .frame(maxWidth: 220)
                        Text(
                            String(
                                format: String(localized: "Checked %lld of %lld resolvers"),
                                model.progress.completed, model.progress.total)
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                    }
                }
                Text("Six public resolvers · each answer comes from the resolver's nearest location.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var statusText: String {
        if model.isRunning {
            guard model.progress.total > 0 else { return String(localized: "Checking…") }
            return String(
                format: String(localized: "Checked %lld of %lld resolvers"),
                model.progress.completed, model.progress.total)
        }
        guard !model.results.isEmpty else { return String(localized: "Ready") }
        let summary = model.summary
        if summary.expectedValue != nil {
            return String(
                format: String(localized: "%lld of %lld match"),
                summary.matchingCount, model.results.count)
        }
        return String(
            format: String(localized: "%lld of %lld answers"),
            summary.successfulCount, model.results.count)
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        guard !model.results.isEmpty else { return .neutral }
        let summary = model.summary
        if summary.expectedValue != nil {
            return summary.allMatch ? .good : .warning
        }
        if summary.failedCount == model.results.count { return .warning }
        return summary.consistent ? .good : .warning
    }

    private var summary: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(
                        title: "Answers",
                        value: "\(model.summary.successfulCount)/\(model.results.count)")
                    ToolkitMetric(
                        title: "Failed",
                        value: "\(model.summary.failedCount)",
                        tint: model.summary.failedCount > 0 ? AppPalette.warning : .primary)
                    ToolkitMetric(
                        title: "No records",
                        value: "\(model.summary.emptyCount)",
                        tint: model.summary.emptyCount > 0 ? AppPalette.warning : .primary)
                    ToolkitMetric(
                        title: "Matching",
                        value: model.summary.expectedValue == nil
                            ? "—" : "\(model.summary.matchingCount)/\(model.results.count)",
                        tint: model.summary.expectedValue == nil
                            ? .primary : (model.summary.allMatch ? AppPalette.ok : AppPalette.warning))
                    ToolkitMetric(
                        title: "Consistent",
                        value: model.summary.consistent ? String(localized: "Yes") : String(localized: "No"),
                        tint: model.summary.consistent ? AppPalette.ok : AppPalette.warning)
                    ToolkitMetric(title: "Record", value: model.type.label)
                    Spacer()
                }
                Divider()
                if let expected = model.summary.expectedValue {
                    HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                        Text("Expected value")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(verbatim: expected)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                    Text("Actual answers")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(
                        verbatim: model.summary.actualAnswers.isEmpty
                            ? "—" : model.summary.actualAnswers.joined(separator: ", ")
                    )
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var resultsTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Resolvers")
                    Spacer()
                    Text(model.host)
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: propagationColumns,
                    rows: model.results, initialKey: "resolver"
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        model.results.count, row: 32, header: 42, minimum: 230,
                        maximum: 440))
            }
        }
    }

    private var propagationColumns: [AppTableColumn<DNSPropagationResult>] {
        [
            AppTableColumn(
                id: "resolver", title: "Resolver", minWidth: 190,
                value: { .text($0.resolver.name) }
            ) { result in
                HStack(spacing: DesignToken.Spacing.micro) {
                    Circle()
                        .fill(color(for: result.state))
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                    Text(result.resolver.name)
                        .font(.caption)
                    Text(result.resolver.address ?? "")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
            },
            AppTableColumn(
                id: "transport", title: "Transport", minWidth: 86,
                value: { .text($0.transportLabel) }
            ) { result in
                ToolkitTypeBadge(text: result.transportLabel, color: AppPalette.muted)
            },
            AppTableColumn(
                id: "status", title: "Status", minWidth: 96,
                value: { .text($0.state.label) }
            ) { result in
                Text(result.state.label)
                    .font(.caption2)
                    .foregroundColor(color(for: result.state))
            },
            AppTableColumn(
                id: "value", title: "Value", minWidth: 220,
                value: { .text($0.actualAnswerText) }
            ) { result in
                Text(result.actualAnswerText)
                    .font(.caption.monospaced())
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(result.actualAnswerText)
                    .foregroundColor(
                        model.expectedValueMatches(result) ? .primary : AppPalette.warning
                    )
            },
            AppTableColumn(
                id: "queryTime", title: "Query time", minWidth: 95,
                value: { .number($0.milliseconds) }
            ) { result in
                Text(result.isSuccess ? "\(result.milliseconds) ms" : "—")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
        ]
    }

    private func color(for state: DNSPropagationState) -> Color {
        switch state {
        case .answered: return AppPalette.ok
        case .empty: return AppPalette.warning
        case .failed: return AppPalette.danger
        }
    }

    private func isDetailed(_ result: DNSPropagationResult) -> Bool {
        let value = result.actualAnswerText
        return result.state != .answered || value.count > DNSRecordPresentation.longValueThreshold
    }

    /// Full values for long answers, empty replies and failures, with the
    /// transport and resolver written out so nothing is hidden by truncation.
    private var detailsCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Details")
                ForEach(model.results.filter(isDetailed), id: \.id) { result in
                    Text(verbatim: result.detailLine)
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
        let document = DNSPropagationCopy.document(
            host: model.host, type: model.type, expected: model.expected, results: model.results)
        Clipboard.copy(document.text)
    }
}

extension DNSPropagationToolModel {
    /// True when the result is an answer that matches the expected value, or
    /// when no expected value was entered. Failures and empty replies are
    /// flagged in the table instead of looking like a match.
    fileprivate func expectedValueMatches(_ result: DNSPropagationResult) -> Bool {
        guard let expected = summary.expectedValue else {
            return result.state == .answered
        }
        return result.state == .answered
            && result.values.allSatisfy { $0.caseInsensitiveCompare(expected) == .orderedSame }
    }
}
