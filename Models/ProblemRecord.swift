import Foundation
import LanFiCore

/// What to open when the reader presses "Check next". It names a surface; it
/// never starts a check by itself.
enum ProblemCheck: String, Equatable, Sendable {
    case diagnostics
    case toolkit
}

extension ReliabilitySignal {
    /// Disconnects, failed roams and weak stretches are explained by the
    /// diagnostics run; channel, security, deauth and integrity signals are
    /// looked at on the Wi-Fi workspace, where the evidence lives.
    var suggestedCheck: ProblemCheck {
        switch self {
        case .disconnected, .roamingFailure, .weakSignal, .dnsMismatch:
            return .diagnostics
        case .deauthBurst, .securityChanged, .channelChanged, .gatewayChanged,
            .vpnDropped, .vpnLeak:
            return .toolkit
        }
    }
}

/// A reliability problem kept after it crossed the threshold, with the ids of
/// the samples, events and diagnostics report that back it.
///
/// The record is a snapshot of evidence, not a second history: samples and
/// events still live in `monitor.json` and reports in `diagnostics-history.json`,
/// and the ids point into them.
struct ProblemRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let ssid: String
    let bssid: String
    let signal: ReliabilitySignal
    let firstSeen: Date
    var lastSeen: Date
    var count: Int
    var eventIDs: [UUID]
    var sampleIDs: [UUID]
    var diagnosticReportID: String?

    var suggestedCheck: ProblemCheck { signal.suggestedCheck }
}

enum ProblemRecordPolicy {
    /// The same signal twice on one network is a problem; once is an event.
    static let minimumEvents = 2
    static let maximumRecords = 50
    static let maximumEvidenceIDs = 20
    /// How long after the last sighting the record looks for what came next.
    static let followUpWindow: TimeInterval = 6 * 60 * 60
}

/// What happened on the same network after the record's last sighting.
struct ProblemFollowUp: Equatable, Sendable {
    let from: Date
    let to: Date
    let sampleCount: Int
    let weakShare: Double
    let additionalEvents: Int
    let observedSeconds: TimeInterval
    /// False while the window is still running.
    let isComplete: Bool

    var hasSamples: Bool { sampleCount > 0 }
}

/// Builds and updates finding records from the monitor history, and answers
/// what happened in the follow-up window.
///
/// Both halves are pure functions over a `MonitorSnapshot`, so the acceptance
/// case — a synthetic snapshot plus one diagnostics report yielding a record
/// with both kinds of evidence — is a unit test.
enum ProblemRecordBuilder {
    static func records(
        from snapshot: MonitorSnapshot, existing: [ProblemRecord] = [],
        reports: [DiagnosticsReport] = []
    ) -> [ProblemRecord] {
        var byGroup: [GroupKey: [MonitorEvent]] = [:]
        for event in snapshot.events {
            guard event.kind.reliabilitySignal != nil else { continue }
            byGroup[GroupKey(ssid: label(event.ssid), signal: event.kind.reliabilitySignal!), default: []]
                .append(event)
        }

        var records: [ProblemRecord] = []
        for (key, events) in byGroup {
            guard events.count >= ProblemRecordPolicy.minimumEvents else { continue }
            let sorted = events.sorted { $0.at < $1.at }
            guard let first = sorted.first, let last = sorted.last else { continue }
            let previous = existing.first { $0.ssid == key.ssid && $0.signal == key.signal }
            let reportID =
                previous?.diagnosticReportID
                ?? matchingReport(for: key, firstSeen: first.at, lastSeen: last.at, reports: reports)
            records.append(
                ProblemRecord(
                    id: previous?.id ?? UUID(),
                    ssid: key.ssid,
                    bssid: nearestBSSID(for: key.ssid, events: sorted, snapshot: snapshot),
                    signal: key.signal,
                    firstSeen: min(previous?.firstSeen ?? first.at, first.at),
                    lastSeen: max(previous?.lastSeen ?? last.at, last.at),
                    count: sorted.count,
                    eventIDs: Array(sorted.suffix(ProblemRecordPolicy.maximumEvidenceIDs).map(\.id)),
                    sampleIDs: sampleIDs(
                        for: key.ssid, between: first.at, and: last.at, snapshot: snapshot),
                    diagnosticReportID: reportID))
        }
        // Records whose events fell out of the window stay as history: they are
        // not rewritten, only their follow-up keeps ageing.
        let rebuilt = Set(records.map(\.id))
        for previous in existing where !rebuilt.contains(previous.id) {
            records.append(previous)
        }
        return Array(
            records.sorted { $0.lastSeen > $1.lastSeen }
                .prefix(ProblemRecordPolicy.maximumRecords))
    }

    static func followUp(
        for record: ProblemRecord, snapshot: MonitorSnapshot, now: Date
    ) -> ProblemFollowUp? {
        guard now > record.lastSeen else { return nil }
        let windowEnd = min(now, record.lastSeen.addingTimeInterval(ProblemRecordPolicy.followUpWindow))
        let label = record.ssid
        let samples = snapshot.samples.filter {
            $0.ssid == label && $0.at > record.lastSeen && $0.at <= windowEnd
        }
        let events = snapshot.events.filter { event in
            guard event.kind.reliabilitySignal == record.signal else { return false }
            return event.ssid == label && event.at > record.lastSeen && event.at <= windowEnd
        }
        let weak = samples.filter { $0.rssi <= -75 }.count
        let window = windowEnd.timeIntervalSince(record.lastSeen)
        return ProblemFollowUp(
            from: record.lastSeen, to: windowEnd, sampleCount: samples.count,
            weakShare: samples.isEmpty ? 0 : Double(weak) / Double(samples.count),
            additionalEvents: events.count,
            observedSeconds: window,
            isComplete: now >= record.lastSeen.addingTimeInterval(ProblemRecordPolicy.followUpWindow))
    }

    /// The diagnostics run that looked at this network after the problem
    /// started, preferring a report that ran before the follow-up window closed.
    static func matchingReport(
        ssid: String, firstSeen: Date, lastSeen: Date, reports: [DiagnosticsReport]
    ) -> String? {
        reports
            .filter { report in
                guard report.snapshot.ssid == ssid, report.startedAt >= firstSeen else {
                    return false
                }
                return report.startedAt
                    <= lastSeen.addingTimeInterval(ProblemRecordPolicy.followUpWindow)
            }
            .max { $0.startedAt < $1.startedAt }?
            .id
    }

    private static func matchingReport(
        for key: GroupKey, firstSeen: Date, lastSeen: Date, reports: [DiagnosticsReport]
    ) -> String? {
        matchingReport(ssid: key.ssid, firstSeen: firstSeen, lastSeen: lastSeen, reports: reports)
    }

    struct GroupKey: Hashable {
        let ssid: String
        let signal: ReliabilitySignal
    }

    private static func label(_ ssid: String) -> String {
        ssid.isEmpty ? String(localized: "Hidden network") : ssid
    }

    private static func nearestBSSID(
        for ssid: String, events: [MonitorEvent], snapshot: MonitorSnapshot
    ) -> String {
        if let bssid = events.last(where: { !$0.bssid.isEmpty })?.bssid { return bssid }
        return snapshot.samples.last(where: { $0.ssid == ssid })?.bssid ?? ""
    }

    /// Up to the evidence cap, the samples closest to the sightings.
    private static func sampleIDs(
        for ssid: String, between start: Date, and end: Date, snapshot: MonitorSnapshot
    ) -> [UUID] {
        snapshot.samples
            .filter { $0.ssid == ssid && $0.at >= start && $0.at <= end }
            .suffix(ProblemRecordPolicy.maximumEvidenceIDs)
            .map(\.id)
    }
}
