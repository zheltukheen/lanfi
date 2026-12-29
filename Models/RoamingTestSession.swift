import Foundation
import LanFiCore

/// App-level owner of the Roaming Test walk. The loss probe keeps running
/// when the screen is left, and returning shows the same run and the same
/// Stop control instead of a silently cancelled probe.
@MainActor
final class RoamingTestSession: ObservableObject {
    static let shared = RoamingTestSession()

    /// Nil means "use all history"; a date limits the window to one walk.
    @Published private(set) var walkStart: Date?
    private(set) var walkID: UUID?
    @Published private(set) var frozen: WalkSnapshot?

    struct WalkSnapshot {
        let end: Date
        let gateway: String?
        let samples: [MonitorSample]
        let events: [MonitorEvent]
        let probes: [RoamProbeSample]
        let connected: NetworkModel?
        let visible: [NetworkModel]
    }

    var walking: Bool { walkStart != nil && frozen == nil }

    func window<T>(_ values: [T], at date: KeyPath<T, Date>, through end: Date? = nil) -> [T] {
        guard let walkStart else { return values }
        let cutoff = end ?? frozen?.end ?? .distantFuture
        return values.filter { $0[keyPath: date] >= walkStart && $0[keyPath: date] <= cutoff }
    }

    func finish(
        samples: [MonitorSample], events: [MonitorEvent], connected: NetworkModel?,
        visible: [NetworkModel], at end: Date = Date()
    ) {
        guard walking, let walkStart, end >= walkStart else { return }
        frozen = WalkSnapshot(
            end: end, gateway: probe.gateway, samples: window(samples, at: \.at, through: end),
            events: window(events, at: \.at, through: end),
            probes: window(probe.samples, at: \.at, through: end),
            connected: connected, visible: visible)
    }

    func reportText(samples: [MonitorSample], assessment: RoamingAssessment?) -> String {
        let formatter = ISO8601DateFormatter()
        let start = walkStart ?? samples.map(\.at).min()
        let end = frozen?.end ?? samples.map(\.at).max()
        var lines = [
            "LanFi · " + String(localized: "Roaming Test"),
            walkID?.uuidString ?? String(localized: "Use all history"),
            (start.map { formatter.string(from: $0) } ?? "—") + " – " + (end.map { formatter.string(from: $0) } ?? "—"),
            String(localized: "Samples") + ": " + String(samples.count),
        ]
        lines.append(
            ["When", "From", "To", "Signal", "Loss", "Reconnect"].map {
                String(localized: String.LocalizationValue($0))
            }.joined(separator: "  "))
        let transitions = RoamingAnalyzer.transitions(from: samples)
        for transition in transitions {
            let impact = assessment?.impact(for: transition)
            let loss = impact.map { String(format: "%.0f%%", $0.packetLossPercent) } ?? "—"
            let reconnect = impact?.reconnectMilliseconds.map { "\($0) ms" } ?? "—"
            lines.append(
                "\(formatter.string(from: transition.at))  \(transition.fromBSSID) → \(transition.toBSSID)  \(transition.rssiBefore) → \(transition.rssiAfter) dBm  \(loss)  \(reconnect)"
            )
        }
        return lines.joined(separator: "\n")
    }

    let probe: RoamPingProbe

    init(probe: RoamPingProbe? = nil) {
        self.probe = probe ?? RoamPingProbe()
    }

    var isProbing: Bool { probe.isRunning }

    func startWalk(at date: Date = Date()) {
        guard !walking else { return }
        frozen = nil
        walkID = UUID()
        walkStart = date
    }

    func useAllHistory() {
        frozen = nil
        walkID = nil
        walkStart = nil
    }

    func toggleProbe() {
        if probe.isRunning {
            probe.stop()
        } else {
            probe.start()
        }
    }

    func stopProbe() {
        probe.stop()
    }
}
