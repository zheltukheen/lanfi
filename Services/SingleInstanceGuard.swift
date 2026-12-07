import AppKit

/// Hands a second launch of the app to the copy that is already running.
///
/// macOS starts a second process for the same bundle whenever the app is opened
/// from a second path — the Dock plus Finder, a re-open during an update, a
/// terminal `open` after the app was moved. Two copies would keep two sets of
/// stores and two capture sessions over the same interfaces, so the new process
/// brings the running copy forward and stops before it opens anything.
enum SingleInstanceGuard {
    /// Set to `1` to let several copies of the same bundle run side by side.
    /// UI tests, previews and development builds rely on it; the shipped app
    /// never sets it.
    static let allowMultipleKey = "LANFI_ALLOW_MULTIPLE_INSTANCES"

    /// `true` when another copy was activated and this process should exit.
    ///
    /// The parameters exist so the decision can be tested without launching a
    /// second process: the real call passes the running app's own bundle
    /// identifier, its own pid and the current environment.
    static func activateExistingInstance(
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        processIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        guard environment[allowMultipleKey] != "1" else { return false }
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return false }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        guard
            let existing = running.first(where: { $0.processIdentifier != processIdentifier })
        else { return false }
        if #available(macOS 14.0, *) {
            existing.activate()
        } else {
            existing.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        }
        return true
    }
}
