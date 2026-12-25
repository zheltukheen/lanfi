import AppKit
import SwiftUI

/// Every "nothing to show" case in one place: no scan yet, no networks, no
/// permission, no Wi-Fi hardware, failed scan, stale data and over-filtering.
/// Each state names the cause and offers the action that fixes it.
struct EmptyScanView: View {
    let placeholder: WorkspacePlaceholder
    var onRefresh: () -> Void = {}
    var onAllowLocation: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onClearFilters: () -> Void = {}
    var onResume: () -> Void = {}

    var body: some View {
        AppEmptyState(
            icon: icon,
            title: Text(title),
            message: Text(message),
            details: {
                if case .noNetworks = placeholder {
                    Text(VisibilityAdvisor.emptyScanHint)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Theme.Layout.emptyStateMessageWidth)
                }
            },
            actions: {
                actions
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Surface.panel)
    }

    private var icon: String {
        switch placeholder {
        case .filtered: return "line.3.horizontal.decrease.circle"
        case .noPermission: return "location.slash"
        case .noWiFiHardware: return "wifi.slash"
        case .scanFailed: return "exclamationmark.triangle"
        case .staleData: return "clock.badge.exclamationmark"
        case .scanning: return "arrow.triangle.2.circlepath"
        case .paused: return "pause.circle"
        case .archive: return "clock.arrow.circlepath"
        case .noScan, .noNetworks: return "wifi.router"
        case .none: return "wifi.router"
        }
    }

    private func formatted(_ date: Date?) -> String? {
        date?.formatted(date: .abbreviated, time: .shortened)
    }

    private var title: String {
        switch placeholder {
        case .filtered: return String(localized: "No matching networks")
        case .noPermission: return String(localized: "Location access is off")
        case .noWiFiHardware: return String(localized: "No Wi-Fi hardware")
        case .scanFailed: return String(localized: "Scan failed")
        case .staleData: return String(localized: "The scan stopped updating")
        case .scanning: return String(localized: "Scanning…")
        case .paused: return String(localized: "Scanning paused")
        case .archive: return String(localized: "Empty archive session")
        case .noScan: return String(localized: "No scan yet")
        case .noNetworks: return String(localized: "No networks found")
        case .none: return ""
        }
    }

    private var message: String {
        switch placeholder {
        case .filtered:
            return String(localized: "Clear the search or filters to see all nearby networks.")
        case .noPermission:
            return String(
                localized:
                    "macOS hides SSIDs and BSSIDs from apps without Location Services. Other scan data still works."
            )
        case .noWiFiHardware:
            return String(
                localized:
                    "macOS did not report a Wi-Fi interface. Check that this Mac has Wi-Fi and that the radio is on."
            )
        case .scanFailed(let detail):
            return detail
        case .staleData:
            return String(
                localized:
                    "The newest scan is older than expected, so the table may not match what is in the air right now."
            )
        case .scanning:
            return String(localized: "Waiting for the first scan to finish.")
        case .paused(let date):
            if let text = formatted(date) {
                return String(
                    format: String(localized: "Paused. Newest scan: %@."), text)
            }
            return String(localized: "Paused.")
        case .archive(let date):
            if let text = formatted(date) {
                return String(
                    format: String(localized: "This archive has no networks saved. Captured %@."),
                    text)
            }
            return String(localized: "This archive has no networks saved.")
        case .noScan:
            return String(
                localized:
                    "LanFi scans automatically every few seconds. Refresh now if you expected results already."
            )
        case .noNetworks:
            return String(
                localized: "Move closer to an access point and refresh the scan.")
        case .none:
            return ""
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch placeholder {
        case .filtered:
            Button("Clear Filters", action: onClearFilters)
                .buttonStyle(.bordered)
                .controlSize(.small)
        case .noPermission:
            HStack(spacing: DesignToken.Spacing.small) {
                Button("Allow Access", action: onAllowLocation)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Open System Settings", action: onOpenSettings)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        case .paused, .archive:
            HStack(spacing: DesignToken.Spacing.small) {
                Button("Continue Scanning", action: onResume)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Refresh Now", action: onRefresh)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        case .scanning:
            EmptyView()
        case .noScan, .noNetworks, .scanFailed, .noWiFiHardware, .staleData:
            HStack(spacing: DesignToken.Spacing.small) {
                Button("Refresh Now", action: onRefresh)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                if case .noWiFiHardware = placeholder {
                    Button("Open System Settings", action: onOpenSettings)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        case .none:
            EmptyView()
        }
    }
}

/// Shown above a populated table when scans stopped arriving.
struct StaleDataBanner: View {
    let lastScan: Date?
    var onRefresh: () -> Void

    var body: some View {
        AppBanner(
            Text(staleMessage),
            tone: .warning,
            icon: "clock.badge.exclamationmark",
            style: .strip,
            actions: {
                Button("Refresh Now", action: onRefresh)
                    .controlSize(.small)
            }
        )
    }

    private var staleMessage: String {
        guard let lastScan else { return String(localized: "The scan may have stalled.") }
        return String(
            format: String(localized: "Showing data from %@; the scan may have stalled."),
            lastScan.formatted(date: .omitted, time: .shortened))
    }
}

/// Shown above a populated table while auto-refresh is paused or a passive
/// mode is selected.
struct PausedDataBanner: View {
    let lastScan: Date?
    var onResume: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        AppBanner(
            Text(message),
            tone: .info,
            icon: "pause.circle",
            style: .strip,
            actions: {
                HStack(spacing: DesignToken.Spacing.small) {
                    Button("Continue Scanning", action: onResume)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    Button("Refresh Now", action: onRefresh)
                        .controlSize(.small)
                }
            }
        )
    }

    private var message: String {
        guard let lastScan else { return String(localized: "Paused.") }
        return String(
            format: String(localized: "Paused. Newest scan: %@."),
            lastScan.formatted(date: .abbreviated, time: .shortened))
    }
}

struct ScanHealthBanner: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    let health: ScanHealth

    var body: some View {
        AppBanner(
            Text(LocalizedStringKey(health.message)),
            title: Text(LocalizedStringKey(health.title)),
            tone: .danger,
            icon: "eye.slash.fill",
            style: .strip,
            actions: {
                HStack(spacing: DesignToken.Spacing.small) {
                    Button("Open Settings") {
                        viewModel.openSystemLocationSettings()
                    }
                    .controlSize(.small)
                    Button("Check Again") {
                        viewModel.checkLocationAuthorization()
                    }
                    .controlSize(.small)
                    Button {
                        viewModel.dismissScanHealth()
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Dismiss"))
                }
            }
        )
    }
}
