import Foundation

/// Keeps the finding records up to date as the monitor records and diagnostics
/// runs finish.
///
/// Rebuilding is cheap but the monitor ingests on every scan, so it runs at
/// most once a minute and whenever the report that backs a record arrives.
@MainActor
final class ProblemRecordService: ObservableObject {
    static let shared = ProblemRecordService()
    static let rebuildInterval: TimeInterval = 60

    @Published private(set) var records: [ProblemRecord] = []

    private let store: ProblemRecordStore
    private var lastRebuildAt: Date?
    private var lastSnapshot: MonitorSnapshot?

    init(store: ProblemRecordStore = ProblemRecordStore()) {
        self.store = store
        records = store.load()
    }

    /// Folds a monitor snapshot into the records. `now` is injectable so the
    /// throttle does not hide a test's rebuild.
    func rebuild(
        snapshot: MonitorSnapshot, reports: [DiagnosticsReport] = [], now: Date = Date(),
        force: Bool = false
    ) {
        if !force, let lastRebuildAt, now.timeIntervalSince(lastRebuildAt) < Self.rebuildInterval {
            return
        }
        lastRebuildAt = now
        lastSnapshot = snapshot
        let updated = ProblemRecordBuilder.records(
            from: snapshot, existing: records, reports: reports)
        guard updated != records else { return }
        records = updated
        store.save(updated)
    }

    /// Attaches a finished diagnostics run to the records of the network it
    /// looked at, then rebuilds so a record whose evidence was missing picks
    /// the report up.
    func attach(_ report: DiagnosticsReport, now: Date = Date()) {
        if let snapshot = lastSnapshot {
            rebuild(snapshot: snapshot, reports: [report], now: now, force: true)
            return
        }
        guard let ssid = report.snapshot.ssid else { return }
        var updated = records
        var changed = false
        for index in updated.indices where updated[index].ssid == ssid {
            guard updated[index].diagnosticReportID == nil,
                updated[index].firstSeen <= report.startedAt
            else { continue }
            updated[index].diagnosticReportID = report.id
            changed = true
        }
        guard changed else { return }
        records = updated
        store.save(updated)
    }

    func followUp(
        for record: ProblemRecord, snapshot: MonitorSnapshot, now: Date = Date()
    ) -> ProblemFollowUp? {
        ProblemRecordBuilder.followUp(for: record, snapshot: snapshot, now: now)
    }

    func clear() {
        records = []
        lastRebuildAt = nil
        lastSnapshot = nil
        store.clear()
    }
}
