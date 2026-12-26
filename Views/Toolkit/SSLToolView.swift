import AppKit
import SwiftUI
import LanFiCore

struct SSLToolView: View {
    @ObservedObject var model: SSLToolModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let report = model.report {
                    summary(report)
                    chainTable(report)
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
        guard let report = model.report else { return String(localized: "Ready") }
        if report.expired { return String(localized: "Expired") }
        return report.trusted ? String(localized: "Trusted") : String(localized: "Untrusted")
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        guard let report = model.report else { return .neutral }
        if report.expired { return .bad }
        return report.trusted ? .good : .warning
    }

    private func summary(_ report: TLSCertificateReport) -> some View {
        ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.large) {
                Image(systemName: report.expired ? "xmark.shield.fill" : "lock.shield.fill")
                    .font(Theme.Typography.verdictGlyph)
                    .foregroundColor(
                        report.expired ? AppPalette.danger : (report.trusted ? AppPalette.ok : AppPalette.warning))
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    Text(
                        report.expired
                            ? "Certificate has expired"
                            : (report.trusted
                                ? "Certificate chain is trusted"
                                : "Certificate chain is not trusted")
                    )
                    .font(Theme.Typography.cardTitle)
                    Text(
                        "\(report.host):\(report.port) · \(report.certificates.count) certificate\(report.certificates.count == 1 ? "" : "s")"
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    if let days = report.daysRemaining {
                        Text(days >= 0 ? "\(days) days until expiry" : "Expired \(-days) days ago")
                            .font(.caption.weight(.medium))
                            .foregroundColor(
                                report.expired
                                    ? AppPalette.danger : (report.expiresSoon ? AppPalette.warning : .secondary))
                    }
                }
                Spacer()
            }
        }
    }

    private func chainTable(_ report: TLSCertificateReport) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Chain")
                    Spacer()
                    Text("Checked \(report.checkedAt.formatted(date: .omitted, time: .standard))")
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
                            value: { .text($0.subject) }
                        ) { certificate in
                            Text(certificate.subject)
                                .font(.caption)
                                .lineLimit(1)
                        },
                        AppTableColumn(
                            id: "issuer", title: "Issuer", minWidth: 140,
                            value: { .text($0.issuer) }
                        ) { certificate in
                            Text(certificate.issuer)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        },
                        AppTableColumn(
                            id: "notBefore", title: "Not before", minWidth: 90,
                            value: { .number($0.notBefore?.timeIntervalSince1970) }
                        ) { certificate in
                            Text(ToolkitFormat.date(certificate.notBefore))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                        AppTableColumn(
                            id: "notAfter", title: "Not after", minWidth: 90,
                            value: { .number($0.notAfter?.timeIntervalSince1970) }
                        ) { certificate in
                            Text(ToolkitFormat.date(certificate.notAfter))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                    ],
                    rows: report.certificates, initialKey: "notAfter"
                )
                .frame(height: min(CGFloat(report.certificates.count) * 26 + 28, 360))
            }
        }
    }

    private func copy() {
        guard let report = model.report else { return }
        var lines = [
            "LanFi TLS \(report.host):\(report.port)",
            "Trusted: \(report.trusted)",
            "Days remaining: \(report.daysRemaining.map(String.init) ?? "-")",
            "",
        ]
        for certificate in report.certificates {
            lines.append(
                "\(certificate.subject)\t\(certificate.issuer)\t\(ToolkitFormat.date(certificate.notBefore))\t\(ToolkitFormat.date(certificate.notAfter))"
            )
        }
        Clipboard.copy(lines: lines)
    }
}
