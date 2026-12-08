import LanFiCore
import Foundation
import SwiftUI

@MainActor
final class MonitorViewModel: ObservableObject {
    @Published private(set) var snapshot: MonitorSnapshot
    @Published var isRecording: Bool = true {
        didSet {
            UserDefaults.standard.set(isRecording, forKey: Self.recordingKey)
            if !isRecording { scheduleSave(immediately: true) }
        }
    }
    @Published var retention: MonitorRetention = MonitorRetention.defaultRetention {
        didSet {
            UserDefaults.standard.set(retention.rawValue, forKey: Self.retentionKey)
            var trimmed = snapshot
            trimmed.trim(retention: retention.interval, now: clock.now)
            snapshot = trimmed
            scheduleSave(immediately: true)
        }
    }
    @Published var alerts: MonitorAlertSettings = .default {
        didSet { saveAlerts() }
    }

    private static let recordingKey = AppSettingsKey.monitorRecording.rawValue
    private static let retentionKey = AppSettingsKey.monitorRetention.rawValue
    private static let alertsKey = AppSettingsKey.monitorAlerts.rawValue
    private let store: MonitorStore
    private let notifier: any MonitorNotifying
    /// Injected so the retention trim and event timestamps are reproducible.
    private let clock: any Clock
    private var saveTask: Task<Void, Never>?
    private var securityObserver: NSObjectProtocol?

    init(
        clock: any Clock = SystemClock(),
        store: MonitorStore = MonitorStore(),
        notifier: (any MonitorNotifying)? = nil
    ) {
        self.clock = clock
        self.store = store
        self.notifier = notifier ?? MonitorNotifier.shared
        let defaults = UserDefaults.standard
        let savedRecording = defaults.object(forKey: Self.recordingKey) as? Bool ?? true
        let savedRetention =
            MonitorRetention(rawValue: defaults.string(forKey: Self.retentionKey) ?? "")
            ?? MonitorRetention.defaultRetention
        isRecording = savedRecording
        retention = savedRetention
        if let data = defaults.data(forKey: Self.alertsKey),
            let decoded = try? JSONDecoder().decode(MonitorAlertSettings.self, from: data)
        {
            alerts = decoded
        }

        var loaded = store.load()
        loaded.trim(retention: savedRetention.interval, now: clock.now)
        snapshot = loaded

        // P3.7: gateway and DNS findings arrive from `GatewayGuard` through the
        // notification center, so the guard does not own the monitor.
        securityObserver = NotificationCenter.default.addObserver(
            forName: .lanFiSecurityEvent, object: nil, queue: .main
        ) { [weak self] note in
            guard let event = note.userInfo?["event"] as? MonitorEvent else { return }
            Task { @MainActor [weak self] in self?.ingestExternal(event) }
        }
    }

    #if DEBUG
        /// Snapshot harness only: hides the live log from documentation images
        /// without clearing the reviewer's stored history.
        var isDemoMasked = false
    #endif

    var samples: [MonitorSample] {
        #if DEBUG
            if isDemoMasked { return [] }
        #endif
        return snapshot.samples
    }
    var events: [MonitorEvent] {
        #if DEBUG
            if isDemoMasked { return [] }
        #endif
        return snapshot.events
    }
    var peers: [MonitorPeer] {
        snapshot.peers.values.sorted { $0.averageRSSI > $1.averageRSSI }
    }
    var lastSample: MonitorSample? { snapshot.samples.last }
    var statistics: HistoryStatistics? { snapshot.statistics }

    /// G10 verdict over the recorded window. Computed from the snapshot so it
    /// always describes what the monitor currently holds.
    var reliability: ReliabilityAssessment {
        ReliabilityAssessor.assess(
            samples: snapshot.samples.map { ReliabilitySample(at: $0.at, rssi: $0.rssi) },
            signals: snapshot.events.compactMap { event in
                event.kind.reliabilitySignal.map {
                    ReliabilitySignalRecord(signal: $0, at: event.at)
                }
            })
    }
    /// G20: networks present in the stored history, for the per-network picker.
    var reliabilityScopes: [ReliabilityNetworkScope] {
        ReliabilityScopeAssessor.scopes(in: snapshot)
    }

    /// The same assessment scoped to one network or to everything recorded.
    func reliability(for scope: ReliabilityScope) -> NetworkReliabilityAssessment {
        ReliabilityScopeAssessor.assess(scope, snapshot: snapshot)
    }

    /// Every SSID the monitor has seen, for the Settings → Alerts network scope.
    var knownSSIDs: [String] {
        var seen = Set(snapshot.samples.map(\.ssid))
        seen.formUnion(snapshot.events.map(\.ssid))
        seen.formUnion(snapshot.peers.values.map(\.ssid))
        if let current = snapshot.state?.ssid { seen.insert(current) }
        return seen.filter { !$0.isEmpty }.sorted()
    }

    var csv: String { MonitorCSV.make(samples: snapshot.samples) }
    var peersCSV: String { MonitorCSV.make(peers: peers) }

    func ingest(connected: NetworkModel?, visible: [NetworkModel] = []) {
        guard isRecording else { return }

        let previousEventIDs = Set(snapshot.events.map(\.id))
        var updated = snapshot
        let changed = updated.ingest(
            connected: connected, visible: visible, now: clock.now,
            sampleInterval: retention.sampleInterval)
        snapshot = updated
        for event in updated.events where !previousEventIDs.contains(event.id) {
            notifier.notify(event, settings: alerts)
        }
        if changed {
            scheduleSave()
            ProblemRecordService.shared.rebuild(snapshot: snapshot)
        }
    }

    func ingestCapture(_ report: CaptureSecurityReport) {
        guard isRecording else { return }
        let previousEventIDs = Set(snapshot.events.map(\.id))
        var updated = snapshot
        guard updated.ingestCapture(report) else { return }
        snapshot = updated
        for event in updated.events where !previousEventIDs.contains(event.id) {
            notifier.notify(event, settings: alerts)
        }
        scheduleSave()
    }

    /// Folds an externally produced event (gateway/DNS guard) into the log and
    /// the same alert policy as the scan events.
    func ingestExternal(_ event: MonitorEvent) {
        guard isRecording else { return }
        var updated = snapshot
        updated.ingest(event: event)
        snapshot = updated
        notifier.notify(event, settings: alerts)
        scheduleSave()
    }

    func requestNotificationPermission() async -> Bool {
        await notifier.requestAuthorization()
    }

    func clear() {
        saveTask?.cancel()
        saveTask = nil
        snapshot = .empty
        store.clear()
    }

    deinit {
        if let securityObserver {
            NotificationCenter.default.removeObserver(securityObserver)
        }
    }

    private func saveAlerts() {
        guard let data = try? JSONEncoder().encode(alerts) else { return }
        UserDefaults.standard.set(data, forKey: Self.alertsKey)
    }

    private func scheduleSave(immediately: Bool = false) {
        saveTask?.cancel()
        let snapshot = snapshot
        let retention = retention
        let store = store
        saveTask = Task {
            if !immediately {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            guard !Task.isCancelled else { return }
            store.save(snapshot, retention: retention)
        }
    }
}
