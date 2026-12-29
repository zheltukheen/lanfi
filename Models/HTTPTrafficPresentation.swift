import Foundation
import LanFiCore

/// Status classes are shown in words next to the numeric code, so the result
/// stays readable without relying on colour or opacity.
enum HARStatusClass: Equatable {
    case success
    case redirect
    case clientError
    case serverError
    case failed
    case other

    init(_ entry: HAREntry) {
        let status = entry.response.status
        switch status {
        case 0: self = .failed
        case 200..<300: self = .success
        case 300..<400: self = .redirect
        case 400..<500: self = .clientError
        case 500..<600: self = .serverError
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .success: return String(localized: "Success")
        case .redirect: return String(localized: "Redirect")
        case .clientError: return String(localized: "Client error")
        case .serverError: return String(localized: "Server error")
        case .failed: return String(localized: "Failed")
        case .other: return String(localized: "Other")
        }
    }
}

struct HARRequestRow: Identifiable, Equatable {
    let entry: HAREntry

    var id: String { entry.id }
    var statusSummary: String { "\(entry.statusLabel) · \(HARStatusClass(entry).title)" }
    var statusClass: HARStatusClass { HARStatusClass(entry) }
}

/// One timing phase. A phase the archive did not record stays `nil` and reads
/// as "—"; a recorded zero stays zero and is never treated as missing.
struct HARTimingRow: Identifiable, Equatable {
    let name: String
    let milliseconds: Double?

    var id: String { name }
    var isRecorded: Bool { milliseconds != nil }
    var valueText: String {
        guard let milliseconds else { return "—" }
        return HAREntry.milliseconds(milliseconds)
    }

    func barFraction(maxMilliseconds: Double) -> Double? {
        guard let milliseconds else { return nil }
        return milliseconds / max(1, maxMilliseconds)
    }
}

/// Pure presentation for HTTP Traffic: file and visible scope, filtered rows,
/// status words, timing breakdown and redaction wording. Both exports and the
/// inspector read the same filtered entries.
struct HTTPTrafficPresentation: Equatable {
    let traffic: HARTraffic?
    let fileName: String
    let isLoading: Bool
    let errorMessage: String?
    let search: String
    let hostFilter: String
    let statusFilter: HARStatusFilter
    let redactExports: Bool
    let selectedEntryID: String?

    var entries: [HAREntry] {
        guard let traffic else { return [] }
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return traffic.entries.filter { entry in
            (hostFilter.isEmpty || entry.host == hostFilter)
                && statusFilter.matches(entry)
                && (term.isEmpty
                    || entry.request.url.lowercased().contains(term)
                    || entry.request.method.lowercased().contains(term)
                    || entry.response.mimeType.lowercased().contains(term))
        }
    }

    var filteredTraffic: HARTraffic? {
        guard let traffic else { return nil }
        return HARTraffic(version: traffic.version, creator: traffic.creator, entries: entries)
    }

    var insights: HARInsights? {
        filteredTraffic.map { HARTrafficAnalyzer.insights(for: $0) }
    }

    var totalCount: Int { traffic?.entries.count ?? 0 }
    var visibleCount: Int { entries.count }

    var isFiltered: Bool {
        !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !hostFilter.isEmpty || statusFilter != .all
    }

    var fileNameText: String {
        fileName.isEmpty ? String(localized: "No file open") : fileName
    }

    var scopeText: String {
        guard traffic != nil else { return String(localized: "No capture loaded") }
        if isFiltered {
            return String(
                format: String(localized: "Showing %lld of %lld requests"), visibleCount,
                totalCount)
        }
        return String(format: String(localized: "%lld requests"), totalCount)
    }

    var exportScopeText: String {
        guard traffic != nil else { return "" }
        if isFiltered {
            return String(
                format: String(localized: "Exports include %lld of %lld visible requests"),
                visibleCount, totalCount)
        }
        return String(
            format: String(localized: "Exports include all %lld requests"), totalCount)
    }

    var redactionText: String {
        if redactExports {
            return String(
                localized:
                    "Masks Authorization, cookie and token values in exports, the inspector and copied cURL commands. The loaded capture is unchanged."
            )
        }
        return String(
            localized:
                "Exports, the inspector and copied cURL commands show raw credentials."
        )
    }

    var redactionBadge: String {
        redactExports
            ? String(localized: "Redacted") : String(localized: "Raw credentials")
    }

    var selectedEntry: HAREntry? {
        guard let selectedEntryID else { return nil }
        return entries.first { $0.id == selectedEntryID }
    }

    var requestRows: [HARRequestRow] { entries.map(HARRequestRow.init(entry:)) }

    var averageText: String {
        guard let insights, insights.timedRequestCount > 0 else { return "—" }
        return HAREntry.milliseconds(insights.averageMilliseconds)
    }

    var p95Text: String {
        guard let insights, insights.timedRequestCount > 0 else { return "—" }
        return HAREntry.milliseconds(insights.p95Milliseconds)
    }

    var slowestPhaseText: String {
        guard let insights, let phase = insights.slowestPhase else { return "—" }
        return "\(phase.name) · \(HAREntry.milliseconds(phase.milliseconds))"
    }

    /// All seven phases appear. A missing phase has no value and no bar.
    static func timingRows(for entry: HAREntry) -> [HARTimingRow] {
        [
            HARTimingRow(name: "Blocked", milliseconds: entry.timings.blocked),
            HARTimingRow(name: "DNS", milliseconds: entry.timings.dns),
            HARTimingRow(name: "Connect", milliseconds: entry.timings.connect),
            HARTimingRow(name: "TLS", milliseconds: entry.timings.ssl),
            HARTimingRow(name: "Send", milliseconds: entry.timings.send),
            HARTimingRow(name: "Wait", milliseconds: entry.timings.wait),
            HARTimingRow(name: "Receive", milliseconds: entry.timings.receive),
        ]
    }

    static func maxRecordedMilliseconds(in rows: [HARTimingRow]) -> Double {
        rows.compactMap(\.milliseconds).max() ?? 1
    }

    static func totalTimingText(for entry: HAREntry) -> String {
        guard entry.hasRecordedTiming else { return "—" }
        if entry.timings.phases.isEmpty { return entry.durationLabel }
        return HAREntry.milliseconds(entry.timings.total)
    }
}
