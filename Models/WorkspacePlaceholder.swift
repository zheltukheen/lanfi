import Foundation

/// What the Wi-Fi workspace should say instead of an empty table.
///
/// The decision is pure so the whole matrix (launching/scanning, empty result,
/// paused, stale, archive, no permission, no hardware, failed scan, filters)
/// can be tested without CoreWLAN or SwiftUI.
enum WorkspacePlaceholder: Equatable {
    case none
    /// Nothing has been scanned yet.
    case noScan
    /// The first scan is still running and no rows exist yet.
    case scanning
    /// A scan completed and reported no nearby networks.
    case noNetworks
    case noPermission
    case noWiFiHardware
    case scanFailed(String)
    /// Automatic scans are paused or a passive/directed mode is selected.
    case paused(Date?)
    /// Rows exist but the newest scan is older than expected.
    case staleData(Date?)
    /// A loaded archive session has no rows to show.
    case archive(Date?)
    /// Networks exist but the current filters hide all of them.
    case filtered
}

enum WorkspacePlaceholderEvaluator {
    /// A scan interval of 3 s is considered stale after 45 s; slower user
    /// intervals stretch the window so a deliberate 30 s cadence is not flagged.
    static func staleAfter(_ scanInterval: TimeInterval) -> TimeInterval {
        max(45, scanInterval * 10)
    }

    static func evaluate(
        scanHealth: ScanHealth,
        visibleCount: Int,
        totalCount: Int,
        hasActiveFilters: Bool,
        lastScan: Date?,
        isSessionLoaded: Bool,
        scanInterval: TimeInterval,
        effectiveScanInterval: TimeInterval? = nil,
        isScanning: Bool = false,
        isAutoScanPaused: Bool = false,
        scanMode: ScanMode = .active,
        sessionDate: Date? = nil,
        now: Date = Date()
    ) -> WorkspacePlaceholder {
        if totalCount > 0 && visibleCount == 0 && hasActiveFilters {
            return .filtered
        }

        if case .scanFailed(let detail) = scanHealth {
            return .scanFailed(detail)
        }

        switch scanHealth {
        case .noWiFiHardware:
            return .noWiFiHardware
        case .permissionDenied:
            return .noPermission
        default:
            break
        }

        if isSessionLoaded {
            return totalCount == 0 ? .archive(sessionDate ?? lastScan) : .none
        }

        if isAutoScanPaused || scanMode != .active {
            // Paused data is frozen on purpose, so it is never stale; the
            // banner still shows the date and offers resume/refresh.
            return .paused(lastScan)
        }

        if isScanning && totalCount == 0 && lastScan == nil {
            return .scanning
        }

        if case .noNetworks = scanHealth {
            return .noNetworks
        }

        let threshold = staleAfter(effectiveScanInterval ?? scanInterval)
        let isStale = lastScan.map { now.timeIntervalSince($0) > threshold } ?? false

        if totalCount == 0 && lastScan == nil {
            return .noScan
        }
        if isStale {
            return .staleData(lastScan)
        }
        if totalCount == 0 {
            return .noScan
        }
        return .none
    }
}
