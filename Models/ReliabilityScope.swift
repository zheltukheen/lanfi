import Foundation
import LanFiCore

/// One network in the monitor's stored history: an SSID and the BSSIDs seen
/// under it.
struct ReliabilityNetworkScope: Identifiable, Equatable {
    let ssid: String
    let bssids: [String]
    let sampleCount: Int

    var id: String { ssid }

    /// The label the monitor shows for a sample with no SSID.
    static let hiddenSSID = String(localized: "Hidden network")
}

/// Which slice of the stored history an assessment describes.
enum ReliabilityScope: Hashable {
    case allNetworks
    case network(ssid: String)
}

/// A reliability assessment plus the parts that only make sense per network:
/// which problems came back on separate days, and how many days each did.
struct NetworkReliabilityAssessment: Equatable {
    let scope: ReliabilityScope
    let assessment: ReliabilityAssessment
    /// A signal that appeared on two or more calendar days inside the window.
    let recurring: Set<ReliabilitySignal>
    /// Days on which each signal appeared, for the rows that are recurring.
    let daysBySignal: [ReliabilitySignal: Int]

    func days(for signal: ReliabilitySignal) -> Int {
        daysBySignal[signal] ?? 0
    }
}

/// Scopes the monitor history to one network and scores it exactly as the
/// all-networks card does.
///
/// Nothing new is recorded: every sample already carries its SSID and every
/// event its SSID, so a network view is a filter plus the same assessor. The
/// all-networks assessment is the default so the existing card keeps its
/// meaning, and coverage/gaps are computed after filtering, so one network's
/// silence is never reported as another's.
enum ReliabilityScopeAssessor {
    /// Networks in the stored samples, busiest first. An SSID whose samples
    /// are all hidden networks still gets a row, so it can be selected.
    static func scopes(in snapshot: MonitorSnapshot) -> [ReliabilityNetworkScope] {
        var bssids: [String: Set<String>] = [:]
        var counts: [String: Int] = [:]
        for sample in snapshot.samples {
            let ssid = sample.ssid.isEmpty ? ReliabilityNetworkScope.hiddenSSID : sample.ssid
            counts[ssid, default: 0] += 1
            if !sample.bssid.isEmpty {
                bssids[ssid, default: []].insert(sample.bssid.uppercased())
            }
        }
        return counts.map { ssid, count in
            ReliabilityNetworkScope(
                ssid: ssid, bssids: (bssids[ssid] ?? []).sorted(), sampleCount: count)
        }
        .sorted { lhs, rhs in
            if lhs.sampleCount != rhs.sampleCount { return lhs.sampleCount > rhs.sampleCount }
            return lhs.ssid.localizedStandardCompare(rhs.ssid) == .orderedAscending
        }
    }

    static func assess(
        _ scope: ReliabilityScope, snapshot: MonitorSnapshot
    ) -> NetworkReliabilityAssessment {
        let samples: [MonitorSample]
        let events: [MonitorEvent]
        switch scope {
        case .allNetworks:
            samples = snapshot.samples
            events = snapshot.events
        case .network(let ssid):
            let label = ssid.isEmpty ? ReliabilityNetworkScope.hiddenSSID : ssid
            samples = snapshot.samples.filter { sample in
                (sample.ssid.isEmpty ? ReliabilityNetworkScope.hiddenSSID : sample.ssid) == label
            }
            events = snapshot.events.filter { event in
                (event.ssid.isEmpty ? ReliabilityNetworkScope.hiddenSSID : event.ssid) == label
            }
        }

        let records = events.compactMap { event -> ReliabilitySignalRecord? in
            guard let signal = event.kind.reliabilitySignal else { return nil }
            return ReliabilitySignalRecord(signal: signal, at: event.at)
        }
        let assessment = ReliabilityAssessor.assess(
            samples: samples.map { ReliabilitySample(at: $0.at, rssi: $0.rssi) },
            signals: records)

        let days = distinctDays(records)
        return NetworkReliabilityAssessment(
            scope: scope, assessment: assessment,
            recurring: Set(days.filter { $0.value >= 2 }.keys), daysBySignal: days)
    }

    /// Days on which each signal appeared, for every signal with a record.
    static func distinctDays(_ records: [ReliabilitySignalRecord]) -> [ReliabilitySignal: Int] {
        var days: [ReliabilitySignal: Int] = [:]
        for (signal, dates) in Dictionary(grouping: records, by: \.signal) {
            days[signal] = Set(dates.map { Calendar.current.startOfDay(for: $0.at) }).count
        }
        return days
    }
}
