import LanFiCore
import Foundation
import SwiftUI

// MARK: - Speed test

@MainActor
final class SpeedTestToolModel: ObservableObject {
    @Published private(set) var report: ThroughputReport?
    @Published private(set) var reportMeasurement: ThroughputMeasurement?
    @Published private(set) var history: [ThroughputMeasurement] = []
    @Published private(set) var unreadHistoryCount = 0
    @Published var historyMessage: String?
    /// Success feedback for A05 clear/save operations, separate from errors.
    @Published private(set) var historyNotice: String?
    @Published private(set) var lastClearedHistoryCount: Int?
    /// Selected AP group survives leaving the screen and Back/Forward because
    /// the model owns it, not the view.
    @Published var selectedHistoryNetworkKey: String?
    @Published var schedule: SpeedTestSchedule {
        didSet {
            defaults.set(schedule.rawValue, forKey: Self.scheduleKey)
            if schedulerEnabled { startScheduler() }
        }
    }
    @Published private(set) var isRunning = false
    @Published private(set) var lastAttemptAt: Date?
    @Published var errorMessage: String?

    private static let scheduleKey = AppSettingsKey.speedTestSchedule.rawValue
    private let historyStore: ThroughputHistoryStore
    private let defaults: UserDefaults
    private let runner: @Sendable () async throws -> ThroughputReport
    private let networkProvider: @Sendable () -> SpeedTestNetwork?
    private let clock: @Sendable () -> Date
    private let schedulerEnabled: Bool
    private var task: Task<Void, Never>?
    private var scheduleTask: Task<Void, Never>?
    private var activeRun: ActiveRun?
    /// True while the shown report is the record loaded from disk at launch.
    private var reportFromHistory = false

    private struct ActiveRun {
        let id: UUID
        let network: SpeedTestNetwork?
        let startedAt: Date
        let runner: @Sendable () async throws -> ThroughputReport
    }

    init(
        runner: @escaping @Sendable () async throws -> ThroughputReport = {
            try await ThroughputTester.run()
        },
        network: @escaping @Sendable () -> SpeedTestNetwork? = {
            ThroughputNetworkSampler.current()
        },
        historyStore: ThroughputHistoryStore = ThroughputHistoryStore(),
        defaults: UserDefaults = .standard,
        clock: @escaping @Sendable () -> Date = { Date() },
        schedulerEnabled: Bool = true
    ) {
        self.historyStore = historyStore
        self.defaults = defaults
        self.runner = runner
        self.networkProvider = network
        self.clock = clock
        self.schedulerEnabled = schedulerEnabled
        schedule =
            SpeedTestSchedule(rawValue: defaults.string(forKey: Self.scheduleKey) ?? "") ?? .off
        let loaded = historyStore.loadResult()
        history = loaded.items
        report = loaded.items.last?.report
        reportMeasurement = loaded.items.last
        reportFromHistory = loaded.items.last != nil
        unreadHistoryCount = loaded.unreadCount
        if let error = loaded.error {
            historyMessage = String(
                format: String(localized: "%lld history entries could not be read: %@"),
                loaded.unreadCount, error.localizedDescription)
        }
        if schedulerEnabled { startScheduler() }
    }

    var nextRun: Date? {
        let last = [history.last?.testedAt, lastAttemptAt].compactMap { $0 }.max()
        return schedule.nextRun(after: last)
    }

    var scheduleState: SpeedTestScheduleState {
        SpeedTestScheduleState(schedule: schedule, nextRun: nextRun)
    }

    var scheduleSummary: String {
        schedule == .off
            ? String(localized: "Schedule: Off")
            : String(format: String(localized: "Schedule: %@"), schedule.title)
    }

    var runningStartedAt: Date? { activeRun?.startedAt }

    /// Per-network roll-ups, most recently tested network first.
    var networkGroups: [SpeedTestNetworkHistory] {
        SpeedTestHistoryIndex.groups(history)
    }

    /// A selected group that disappeared after a clear or trim falls back to
    /// All networks instead of showing an empty card.
    var effectiveHistoryNetworkKey: String? {
        guard let selectedHistoryNetworkKey else { return nil }
        return networkGroups.contains { $0.id == selectedHistoryNetworkKey }
            ? selectedHistoryNetworkKey : nil
    }

    func selectHistoryNetwork(_ key: String?) {
        selectedHistoryNetworkKey = key
    }

    func measurements(forNetwork key: String?) -> [ThroughputMeasurement] {
        SpeedTestHistoryIndex.measurements(history, for: key)
    }

    /// The date, network/AP and age of the displayed result. While a new run
    /// is active the previous result is marked as previous, not current.
    func resultContext(now: Date? = nil) -> SpeedTestResultContext? {
        guard let report else { return nil }
        let current = now ?? clock()
        let source: SpeedTestResultSource =
            isRunning ? .previous : (reportFromHistory ? .saved : .current)
        return SpeedTestResultContext(
            testedAt: report.testedAt,
            network: reportMeasurement?.network,
            ageSeconds: max(0, current.timeIntervalSince(report.testedAt)),
            source: source)
    }

    /// Starts a manual or scheduled run. Returns false when a run already owns
    /// the slot, so the caller can show "already running" instead of starting a
    /// second `networkQuality`.
    @discardableResult
    func run() -> Bool {
        guard let run = beginRun() else { return false }
        task = Task { [weak self] in
            await self?.execute(run)
        }
        return true
    }

    /// Starts a run and waits for it. Used by Internet Check, which must know
    /// whether the shared slot was accepted before it reports a full check.
    @discardableResult
    func measure() async -> Bool {
        guard let run = beginRun() else { return false }
        await execute(run)
        return true
    }

    private func beginRun() -> ActiveRun? {
        guard activeRun == nil else { return nil }
        let started = clock()
        let run = ActiveRun(
            id: UUID(), network: networkProvider(), startedAt: started, runner: runner)
        activeRun = run
        isRunning = true
        errorMessage = nil
        lastAttemptAt = started
        return run
    }

    private func execute(_ run: ActiveRun) async {
        do {
            let measured = try await run.runner()
            guard !Task.isCancelled, activeRun?.id == run.id else { return }
            let stamped = ThroughputReport(
                downloadMbps: measured.downloadMbps,
                uploadMbps: measured.uploadMbps,
                latencyMilliseconds: measured.latencyMilliseconds,
                responsiveness: measured.responsiveness,
                testedAt: run.startedAt
            )
            let measurement = ThroughputMeasurement(
                report: stamped, network: attribution(start: run.network))
            report = stamped
            reportMeasurement = measurement
            reportFromHistory = false
            record(measurement)
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, activeRun?.id == run.id else { return }
            errorMessage = error.localizedDescription
        }
        guard activeRun?.id == run.id else { return }
        activeRun = nil
        isRunning = false
        task = nil
    }

    /// Attributes the result only when the network did not change during the
    /// run; a roamed test stays in the All view without attributing it to the
    /// old or the new network.
    private func attribution(start: SpeedTestNetwork?) -> SpeedTestNetwork? {
        guard let start else { return nil }
        guard let end = networkProvider() else { return start }
        return start.apKey == end.apKey ? start : nil
    }

    /// Stops the active run but keeps the previous report on screen.
    func cancel() {
        cancelActive()
    }

    func clear() {
        cancelActive()
        report = nil
        reportMeasurement = nil
        reportFromHistory = false
        errorMessage = nil
    }

    private func cancelActive() {
        activeRun = nil
        task?.cancel()
        task = nil
        isRunning = false
    }

    func clearHistory() {
        guard activeRun == nil else { return }
        historyNotice = nil
        lastClearedHistoryCount = nil
        let removed = history.count
        guard historyStore.clear() else {
            historyMessage = String(
                format: String(localized: "Could not clear the speed-test history: %@"),
                historyStore.lastError?.localizedDescription ?? "")
            return
        }
        history.removeAll()
        report = nil
        reportMeasurement = nil
        reportFromHistory = false
        selectedHistoryNetworkKey = nil
        unreadHistoryCount = 0
        historyMessage = nil
        lastClearedHistoryCount = removed
        historyNotice = String(
            format: String(localized: "Cleared %lld saved speed tests."), removed)
    }

    private func record(_ measurement: ThroughputMeasurement) {
        historyNotice = nil
        history.append(measurement)
        history.sort { $0.testedAt < $1.testedAt }
        if history.count > 50 {
            history.removeFirst(history.count - 50)
        }
        if !historyStore.save(history) {
            historyMessage = String(
                format: String(localized: "Could not save the speed-test history: %@"),
                historyStore.lastError?.localizedDescription ?? "")
        } else {
            historyMessage = nil
            unreadHistoryCount = 0
        }
    }

    /// Runs the schedule when it is due. `lastAttemptAt` is recorded before a
    /// run, so a failed scheduled attempt waits for the next interval instead
    /// of retrying every minute.
    @discardableResult
    func runScheduledIfDue(now: Date? = nil) -> Bool {
        guard schedule != .off else { return false }
        let current = now ?? clock()
        let lastRun = [history.last?.testedAt, lastAttemptAt].compactMap { $0 }.max()
        guard schedule.isDue(lastRun: lastRun, now: current) else { return false }
        return run()
    }

    private func startScheduler() {
        scheduleTask?.cancel()
        scheduleTask = nil
        guard schedulerEnabled, schedule != .off else { return }
        scheduleTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                _ = self.runScheduledIfDue()
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    break
                }
            }
        }
    }
}
