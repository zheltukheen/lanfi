import Foundation
import LanFiCore

/// One configuration change between a saved scan and the live one. Signal
/// strength is deliberately absent: a walk, a door or a body changes RSSI, and
/// none of that is a configuration change.
struct ConfigDriftEntry: Identifiable, Equatable {
    enum Field: String, Equatable {
        case channel
        case width
        case security
        case band
        case generation
        case ssid
    }

    let field: Field
    let bssid: String
    let ssid: String
    let from: String
    let to: String
    /// True when the new value is worse than the baseline.
    let isRegression: Bool

    var id: String { "\(field.rawValue)-\(bssid)" }

    var title: String {
        switch field {
        case .channel: return String(localized: "Channel")
        case .width: return String(localized: "Width")
        case .security: return String(localized: "Security")
        case .band: return String(localized: "Band")
        case .generation: return String(localized: "Generation")
        case .ssid: return String(localized: "SSID")
        }
    }
}

/// Compares the newest saved snapshot with the live scan and keeps only what a
/// person changed on the access point.
struct ConfigDriftReport: Equatable {
    let baselineLabel: String
    let baselineCreatedAt: Date
    let changes: [ConfigDriftEntry]
    let appearedCount: Int
    let disappearedCount: Int

    var isClean: Bool { changes.isEmpty }
    var regressionCount: Int { changes.filter(\.isRegression).count }

    static func build(baseline: ScanSnapshot, current: [NetworkModel]) -> ConfigDriftReport {
        let now = ScanSnapshotBuilder.snapshot(label: "current", networks: current)
        // The threshold is large on purpose: signal entries are not wanted and
        // are dropped by field below, so no scan-noise row can reach the list.
        let diff = ScanSnapshotDiff.compare(before: baseline, after: now, rssiThreshold: 1000)

        let changes = diff.changed.compactMap { change -> ConfigDriftEntry? in
            guard let field = ConfigDriftEntry.Field(rawValue: fieldKey(change.field)) else { return nil }
            return ConfigDriftEntry(
                field: field,
                bssid: change.bssid,
                ssid: change.ssid,
                from: change.from,
                to: change.to,
                isRegression: isRegression(field: field, from: change.from, to: change.to))
        }
        .sorted { left, right in
            if left.isRegression != right.isRegression { return left.isRegression }
            if left.ssid != right.ssid { return left.ssid < right.ssid }
            return left.id < right.id
        }

        return ConfigDriftReport(
            baselineLabel: baseline.label,
            baselineCreatedAt: baseline.createdAt,
            changes: changes,
            appearedCount: diff.added.count,
            disappearedCount: diff.removed.count)
    }

    /// One sentence for a Shortcut dialog: what changed since the baseline, or
    /// that nothing did. Counts are listed apart, so a regression is not buried
    /// in the total.
    var shortcutSummary: String {
        if isClean { return "No configuration changes since \(baselineLabel)." }
        var parts = ["\(changes.count) \(changes.count == 1 ? "change" : "changes")"]
        if regressionCount > 0 {
            parts.append("\(regressionCount) \(regressionCount == 1 ? "regression" : "regressions")")
        }
        if appearedCount > 0 {
            parts.append(
                "\(appearedCount) \(appearedCount == 1 ? "access point" : "access points") appeared")
        }
        if disappearedCount > 0 {
            parts.append(
                "\(disappearedCount) \(disappearedCount == 1 ? "access point" : "access points") disappeared"
            )
        }
        return "Since \(baselineLabel): " + parts.joined(separator: ", ") + "."
    }

    /// The saved scan a drift report compares against. A chosen snapshot wins;
    /// an empty or stale choice falls back to the newest one, so a deleted save
    /// never leaves the card comparing against nothing.
    static func baseline(in snapshots: [ScanSnapshot], id: String?) -> ScanSnapshot? {
        if let id, !id.isEmpty,
            let chosen = snapshots.first(where: { $0.id.uuidString == id })
        {
            return chosen
        }
        return snapshots.max { $0.createdAt < $1.createdAt }
    }

    /// The diff names fields in English; map them to the report's own cases so
    /// signal and any future field stay out of a configuration report.
    private static func fieldKey(_ field: String) -> String {
        switch field {
        case "Channel": return ConfigDriftEntry.Field.channel.rawValue
        case "Width": return ConfigDriftEntry.Field.width.rawValue
        case "Security": return ConfigDriftEntry.Field.security.rawValue
        case "Band": return ConfigDriftEntry.Field.band.rawValue
        case "Generation": return ConfigDriftEntry.Field.generation.rawValue
        case "SSID": return ConfigDriftEntry.Field.ssid.rawValue
        default: return ""
        }
    }

    private static func isRegression(
        field: ConfigDriftEntry.Field, from: String, to: String
    ) -> Bool {
        switch field {
        case .security:
            return ScanSnapshotDiff.securityRank(to) < ScanSnapshotDiff.securityRank(from)
        case .width:
            guard let before = Int(from), let after = Int(to) else { return false }
            return after < before
        case .generation:
            let before = WiFiStandard.allCases.first { $0.label == from }?.sortOrder ?? 0
            let after = WiFiStandard.allCases.first { $0.label == to }?.sortOrder ?? 0
            return after < before
        case .channel, .band, .ssid:
            return false
        }
    }
}
