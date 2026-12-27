import AppKit
import SwiftUI
import LanFiCore

struct SSLToolView: View {
    @ObservedObject var model: SSLToolModel

    private var presentation: SSLReportPresentation? {
        model.report.map { SSLReportPresentation(report: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let presentation {
                    summary(presentation)
                    chainTable(presentation)
                    if !presentation.longCertificateRows.isEmpty {
                        certificateDetails(presentation)
                    }
                } else if !model.isRunning, model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "lock.shield",
                        title: "Inspect a certificate",
                        message:
                            "Reads the server certificate chain, its issuer and validity dates without sending application data."
                    )
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                // Row 1: input only, so the address field keeps its width.
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, isRunning: model.isRunning, onSubmit: { model.run() }
                    )
                    .disabled(model.isRunning)
                    TextField("Port", text: $model.portText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .disabled(model.isRunning)
                    Spacer(minLength: 0)
                }
                // Row 2: primary action, secondary actions, stable status zone.
                HStack(spacing: DesignToken.Spacing.compact) {
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Inspect", tone: .primary) { model.run() }
                    }
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(model.report == nil)
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(!model.isRunning && model.report == nil && model.errorMessage == nil)
                    Spacer(minLength: DesignToken.Spacing.small)
                    ToolkitStatusLine(
                        text: statusText, tone: statusTone, isRunning: model.isRunning)
                }
            }
        }
    }

    private var statusText: String {
        if model.isRunning { return String(localized: "Handshaking…") }
        if let failure = model.failureKind { return failure.label }
        guard let presentation else { return String(localized: "Ready") }
        return presentation.statusText
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        if model.failureKind != nil { return .bad }
        guard let presentation else { return .neutral }
        switch presentation.statusTone {
        case .neutral: return .neutral
        case .running: return .running
        case .good: return .good
        case .warning: return .warning
        case .bad: return .bad
        }
    }

    private func summary(_ presentation: SSLReportPresentation) -> some View {
        let report = presentation.report
        let tone: Color
        switch presentation.statusTone {
        case .good: tone = AppPalette.ok
        case .warning: tone = AppPalette.warning
        case .bad: tone = AppPalette.danger
        case .neutral, .running: tone = AppPalette.muted
        }
        return ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.large) {
                Image(systemName: presentation.statusTone == .good ? "lock.shield.fill" : "xmark.shield.fill")
                    .font(Theme.Typography.verdictGlyph)
                    .foregroundColor(tone)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    Text(verbatim: presentation.diagnosis.title)
                        .font(Theme.Typography.cardTitle)
                    Text(
                        verbatim:
                            "\(presentation.endpoint) · \(report.certificates.count) certificate\(report.certificates.count == 1 ? "" : "s")"
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    if let days = report.daysRemaining {
                        Text(verbatim: days >= 0 ? "\(days) days until expiry" : "Expired \(-days) days ago")
                            .font(.caption.weight(.medium))
                            .foregroundColor(
                                report.expired
                                    ? AppPalette.danger : (report.expiresSoon ? AppPalette.warning : .secondary))
                    }
                    LabeledContent("Trust source", value: presentation.trustSource)
                        .font(.caption)
                    LabeledContent("Checked", value: presentation.checkedAtText)
                        .font(.caption)
                    if presentation.hasUnknownIssuer {
                        Text("Unknown issuer: the chain names an issuer that could not be read.")
                            .font(.caption2)
                            .foregroundColor(AppPalette.warning)
                    }
                }
                Spacer()
            }
        }
    }

    private func chainTable(_ presentation: SSLReportPresentation) -> some View {
        let rows = presentation.rows
        return ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Chain")
                    Spacer()
                    Text(verbatim: "Checked \(presentation.checkedAtText)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "subject", title: "Subject", minWidth: 160,
                            value: { .text($0.certificate.subject) }
                        ) { row in
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(row.role.label)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Text(row.certificate.subject)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .help(row.certificate.subject)
                            }
                        },
                        AppTableColumn(
                            id: "issuer", title: "Issuer", minWidth: 140,
                            value: { .text($0.certificate.issuer) }
                        ) { row in
                            Text(row.certificate.issuer)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .help(row.certificate.issuer)
                        },
                        AppTableColumn(
                            id: "notBefore", title: "Not before", minWidth: 90,
                            value: { .number($0.certificate.notBefore?.timeIntervalSince1970) }
                        ) { row in
                            Text(ToolkitFormat.date(row.certificate.notBefore))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                        AppTableColumn(
                            id: "notAfter", title: "Not after", minWidth: 90,
                            value: { .number($0.certificate.notAfter?.timeIntervalSince1970) }
                        ) { row in
                            Text(ToolkitFormat.date(row.certificate.notAfter))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                    ],
                    rows: rows, initialKey: "notAfter"
                )
                .frame(height: min(CGFloat(rows.count) * 32 + 28, 360))
            }
        }
    }

    /// Long subject and issuer names are shown in full and stay selectable.
    private func certificateDetails(_ presentation: SSLReportPresentation) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Details")
                ForEach(presentation.longCertificateRows) { row in
                    Text(
                        verbatim:
                            "\(row.role.label)\t\(row.certificate.subject)\t\(row.certificate.issuer)"
                    )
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
        guard let presentation else { return }
        Clipboard.copy(SSLCopy.document(for: presentation).text)
    }
}
