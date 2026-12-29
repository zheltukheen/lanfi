import Foundation
import LanFiCore

/// Legend entry for one heatmap state. Missing samples and missed replies are
/// separate, so an empty cell never reads as a successful fast hop.
struct RouteLegendEntry: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case fast
        case slow
        case noReply
        case unknown
    }

    let kind: Kind
    let label: String

    var id: String { kind.rawValue }
}

/// View data for the route monitor. It always names the target whose samples
/// are shown, separately from the draft in the host field, and reports the
/// actual window of the samples instead of an implied fixed period.
struct RouteMonitorPresentation: Equatable, Sendable {
    let activeTarget: String
    let draftTarget: String
    let samples: [RouteSample]
    let stats: [RouteHopStat]
    let windowStart: Date?
    let windowEnd: Date?
    let latestLatencyMilliseconds: Double?
    let worstLossPercent: Double?
    let legend: [RouteLegendEntry]

    init(activeTarget: String, draftTarget: String, samples: [RouteSample]) {
        self.activeTarget = activeTarget
        let trimmedDraft = draftTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        self.draftTarget = trimmedDraft
        self.samples = samples
        stats = RouteHopStatistics.compute(samples: samples)
        windowStart = samples.first?.at
        windowEnd = samples.last?.at
        latestLatencyMilliseconds = samples.last?.destinationLatencyMilliseconds
        if stats.isEmpty {
            worstLossPercent = nil
        } else {
            worstLossPercent = stats.map(\.lossPercent).max()
        }
        legend = [
            RouteLegendEntry(kind: .fast, label: String(localized: "Fast")),
            RouteLegendEntry(kind: .slow, label: String(localized: "Slow")),
            RouteLegendEntry(kind: .noReply, label: String(localized: "No reply")),
            RouteLegendEntry(kind: .unknown, label: String(localized: "Unknown")),
        ]
    }

    var isShowingAnotherTargetThanDraft: Bool {
        !draftTarget.isEmpty && draftTarget != activeTarget
    }

    var windowDuration: TimeInterval? {
        guard let windowStart, let windowEnd else { return nil }
        return max(0, windowEnd.timeIntervalSince(windowStart))
    }

    var hasUnknownLoss: Bool {
        worstLossPercent == nil && !samples.isEmpty
    }

    var windowText: String? {
        guard let windowStart, let windowEnd else { return nil }
        let start = windowStart.formatted(date: .omitted, time: .shortened)
        let end = windowEnd.formatted(date: .omitted, time: .shortened)
        guard let duration = windowDuration else { return "\(start) – \(end)" }
        let minutes = Int((duration / 60).rounded())
        return String(
            format: String(localized: "%@ – %@ · %lld min · %lld samples"),
            start, end, minutes, samples.count)
    }
}
