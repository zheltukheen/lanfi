import Foundation
import UserNotifications

/// Shared rules for the Settings pages (D07). Each page resolves the same
/// stored value through these helpers, so the restored section, the radio
/// choice, notification consent, rule order, report schedule and menu-bar
/// reading behave the same everywhere and can be tested without a window.

/// Notification consent as the permission section shows it.
enum NotificationConsent: Equatable, Sendable {
    case undecided
    case allowed
    case denied

    init(_ status: UNAuthorizationStatus) {
        switch status {
        case .authorized, .provisional, .ephemeral:
            self = .allowed
        case .denied:
            self = .denied
        case .notDetermined:
            self = .undecided
        @unknown default:
            self = .undecided
        }
    }

    var isAllowed: Bool { self == .allowed }

    var title: String {
        switch self {
        case .undecided: return String(localized: "Not requested")
        case .allowed: return String(localized: "Allowed")
        case .denied: return String(localized: "Denied")
        }
    }
}

/// The scan-interface picker resolved from the saved preference and the
/// adapters macOS exposes right now. A saved adapter that disappeared stays
/// visible as `savedUnavailable` instead of being silently rewritten: the scan
/// falls back to the system default and the page says why.
struct ScanInterfaceSelection: Equatable, Sendable {
    let options: [String]
    let selected: String
    let savedUnavailable: String?

    var usesSystemDefault: Bool { selected.isEmpty }
}

/// What the scheduled-report card says about the saved configuration.
enum ReportScheduleSummary: Equatable, Sendable {
    case off
    case missingFolder(minutes: Int)
    case active(minutes: Int)
}

enum SettingsContract {
    /// The Settings window restores its persisted section. An unknown raw
    /// value falls back to General instead of an empty detail column.
    static func section(rawValue: String?) -> SettingsSection {
        rawValue.flatMap(SettingsSection.init(rawValue:)) ?? .general
    }

    static func scanInterfaceSelection(
        saved: String?, available: [String]
    ) -> ScanInterfaceSelection {
        let value = saved?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty else {
            return ScanInterfaceSelection(
                options: available, selected: "", savedUnavailable: nil)
        }
        if available.contains(value) {
            return ScanInterfaceSelection(
                options: available, selected: value, savedUnavailable: nil)
        }
        return ScanInterfaceSelection(
            options: available, selected: "", savedUnavailable: value)
    }

    /// Moves one item to another index. Out-of-range moves leave the array
    /// untouched, so a repeated click at the top of a list changes nothing.
    static func moved<T>(_ items: [T], from source: Int, to destination: Int) -> [T] {
        guard items.indices.contains(source), items.indices.contains(destination),
            source != destination
        else { return items }
        var copy = items
        let item = copy.remove(at: source)
        copy.insert(item, at: destination)
        return copy
    }

    static func reportScheduleSummary(
        enabled: Bool, minutes: Int, folder: String
    ) -> ReportScheduleSummary {
        guard enabled else { return .off }
        let interval = max(minutes, 5)
        let trimmed = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? .missingFolder(minutes: interval) : .active(minutes: interval)
    }

    /// A state file on disk (the MCP snapshot): missing, or exists with its
    /// last write date and size.
    struct FileState: Equatable, Sendable {
        let exists: Bool
        let modifiedAt: Date?
        let byteCount: Int?

        static func read(path: String) -> FileState {
            let manager = FileManager.default
            guard manager.fileExists(atPath: path),
                let attributes = try? manager.attributesOfItem(atPath: path)
            else {
                return FileState(exists: false, modifiedAt: nil, byteCount: nil)
            }
            return FileState(
                exists: true,
                modifiedAt: attributes[.modificationDate] as? Date,
                byteCount: (attributes[.size] as? NSNumber)?.intValue
            )
        }
    }
}

/// The compact menu-bar reading. No measurement shows "—" instead of a
/// misleading "0 bit/s", and a reading older than two sample intervals is
/// treated as stale.
enum MenuBarReading {
    static let placeholder = "—"

    static func text(
        bytesPerSecond: Double?, unit: ThroughputFormatter.Unit
    ) -> String {
        guard let bytesPerSecond else { return placeholder }
        return ThroughputFormatter.compact(bytesPerSecond, unit: unit)
    }

    static func rate(
        bytesPerSecond: Double?, unit: ThroughputFormatter.Unit
    ) -> String {
        guard let bytesPerSecond else { return placeholder }
        return ThroughputFormatter.rate(bytesPerSecond, unit: unit)
    }

    static func isStale(
        lastSampleAt: Date?, sampleInterval: TimeInterval, now: Date
    ) -> Bool {
        guard let lastSampleAt else { return true }
        let limit = max(sampleInterval * 2, 5)
        return now.timeIntervalSince(lastSampleAt) > limit
    }
}
