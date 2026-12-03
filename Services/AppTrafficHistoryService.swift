import AppKit
import Foundation
import LanFiCore
import UniformTypeIdentifiers

/// P3.6 — samples the per-process `nettop` deltas on a slow cadence and keeps a
/// week of hourly, per-app byte totals in `app-traffic-history.json`.
///
/// It only runs while the user has enabled Process Traffic (the same opt-in),
/// and it stores byte counts only: no domain, URL or payload.
@MainActor
final class AppTrafficHistoryModel: ObservableObject {
    static let shared = AppTrafficHistoryModel()
    static let sampleInterval: TimeInterval = 300

    @Published private(set) var history: AppTrafficHistory = .empty
    @Published private(set) var isSampling = false
    @Published private(set) var lastSampleAt: Date?

    private let poller = RepeatingTimer()
    private var isSampleInFlight = false

    private let file = LocalJSONFile<AppTrafficHistory>(
        url: LanFiPaths.support().appendingPathComponent("app-traffic-history.json"))

    /// Same opt-in switch the Process Traffic screen uses.
    private var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: AppSettingsKey.processTrafficEnabled.rawValue)
    }

    func start() {
        load()
        poller.start(interval: Self.sampleInterval, tolerance: 0.4) { [weak self] in
            await self?.sample()
        }
    }

    func stop() {
        poller.stop()
    }

    var topAppsToday: [(app: String, volume: TrafficVolume)] {
        history.topApps()
    }

    var todayTotal: TrafficVolume {
        history.dayTotal()
    }

    func reset() {
        history = .empty
        save()
    }

    func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "LanFi-app-traffic.csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? history.csv().write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - Sampling

    func sampleNow() async {
        await sample()
    }

    private func sample() async {
        guard isEnabled, !isSampleInFlight else { return }
        isSampleInFlight = true
        isSampling = true
        defer {
            isSampling = false
            isSampleInFlight = false
        }

        guard let deltas = try? await ProcessTrafficService.sample(interval: 3) else { return }
        let now = Date()
        history.record(deltas, at: now, excludingPIDs: [Int(ProcessInfo.processInfo.processIdentifier)])
        history.prune(now: now)
        lastSampleAt = now
        save()
    }

    // MARK: - Persistence

    private func load() {
        if let decoded = file.load() { history = decoded }
    }

    private func save() {
        file.save(history)
    }
}
