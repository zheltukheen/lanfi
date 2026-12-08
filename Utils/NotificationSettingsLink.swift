import AppKit

/// Opens System Settings → Notifications at this app's own row.
///
/// There is no public API for the per-app page and the pane identifier changed
/// with Ventura, so the first URL the workspace accepts wins and the plain
/// Notifications pane is the last resort. The per-app `?id=` fragment is
/// undocumented, which is why every step has a fallback.
///
/// This is the only useful action once permission was denied: macOS does not
/// show the authorization prompt again, so the button cannot re-ask.
enum NotificationSettingsLink {
    static func open() {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let candidates = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)",
            "x-apple.systempreferences:com.apple.preference.notifications?id=\(bundleID)",
            "x-apple.systempreferences:com.apple.preference.notifications",
        ]
        for candidate in candidates {
            guard let url = URL(string: candidate) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }
}
