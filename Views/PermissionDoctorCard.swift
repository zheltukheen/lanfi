import SwiftUI

/// Settings → Privacy → Permission doctor. Shows the three checks separately
/// and never presents the Local Network probe as an on/off setting.
struct PermissionDoctorCard: View {
    @StateObject private var model = PermissionDoctorModel()
    @ObservedObject private var locationAccess = LocationAccessCenter.shared

    var body: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Text("Permission doctor")
                        .font(Theme.Typography.cardTitle)
                    Spacer()
                    Button("Check again") {
                        Task { await model.run() }
                    }
                    .disabled(model.isRunning)
                }
                Text(
                    "Three independent checks: Location Services, Local Network and the Wi-Fi API. macOS does not expose the Local Network switch to apps, so that check reports a probe result, not an on/off setting."
                )
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                if let report = model.report {
                    ForEach(report.checks) { check in
                        checkRow(check)
                    }
                    Text(verbatim: report.summaryText)
                        .font(.caption.weight(.medium))
                        .foregroundColor(summaryColor(report.summary))
                    Text(
                        String(
                            format: String(localized: "Checked at %@"),
                            report.generatedAt.formatted(date: .omitted, time: .shortened))
                    )
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                } else if model.isRunning {
                    ProgressView()
                        .controlSize(.small)
                }

                HStack(spacing: DesignToken.Spacing.small) {
                    Button("Allow Location Access") { locationAccess.request() }
                    Button("Request Local Network") {
                        LocalNetworkAccess.request()
                        Task { await model.run() }
                    }
                    Spacer()
                    Button("Open Location Settings") { locationAccess.openSystemSettings() }
                    Button("Open Local Network Settings") { LocalNetworkAccess.openSettings() }
                }
                .font(.caption)
                Text("These checks do not change any permission. Use System Settings to change access.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .task {
            if model.report == nil { await model.run() }
        }
    }

    private func checkRow(_ check: PermissionCheck) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: stateIcon(check))
                .font(.caption)
                .foregroundColor(stateColor(check.state))
                .frame(width: DesignToken.Layout.rowIconSlot)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack(spacing: DesignToken.Spacing.tight) {
                    Text(verbatim: check.title)
                        .font(Theme.Typography.captionEmphasis)
                    Text(verbatim: stateLabel(check.state))
                        .font(.caption2)
                        .foregroundColor(stateColor(check.state))
                }
                Text(verbatim: check.detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func stateIcon(_ check: PermissionCheck) -> String {
        switch check.state {
        case .ok: return "checkmark.circle"
        case .needsAttention: return "exclamationmark.triangle"
        case .unknown: return "questionmark.circle"
        case .unavailable: return "minus.circle"
        }
    }

    private func stateColor(_ state: PermissionCheck.State) -> Color {
        switch state {
        case .ok: return AppPalette.ok
        case .needsAttention: return AppPalette.warning
        case .unknown, .unavailable: return .secondary
        }
    }

    private func stateLabel(_ state: PermissionCheck.State) -> String {
        switch state {
        case .ok: return String(localized: "OK")
        case .needsAttention: return String(localized: "Needs attention")
        case .unknown: return String(localized: "Unknown")
        case .unavailable: return String(localized: "Unavailable")
        }
    }

    private func summaryColor(_ summary: PermissionDoctorReport.Summary) -> Color {
        switch summary {
        case .allClear: return AppPalette.ok
        case .needsAttention: return AppPalette.warning
        case .inconclusive: return .secondary
        }
    }
}
