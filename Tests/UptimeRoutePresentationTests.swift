import XCTest
import LanFiCore

@MainActor
final class UptimeRoutePresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testConditionsSeparatePendingUpDownStaleAndPaused() {
        let target = makeTarget(intervalMinutes: 5)
        XCTAssertEqual(
            UptimeConditionResolver.condition(target: target, lastCheck: nil, now: now), .pending)
        XCTAssertEqual(
            UptimeConditionResolver.condition(
                target: target,
                lastCheck: check(target, at: now.addingTimeInterval(-60), isUp: true), now: now),
            .up)
        XCTAssertEqual(
            UptimeConditionResolver.condition(
                target: target,
                lastCheck: check(target, at: now.addingTimeInterval(-60), isUp: false), now: now),
            .down)
        XCTAssertEqual(
            UptimeConditionResolver.condition(
                target: target,
                lastCheck: check(target, at: now.addingTimeInterval(-601), isUp: true), now: now),
            .stale)
        XCTAssertEqual(
            UptimeConditionResolver.condition(
                target: target,
                lastCheck: check(target, at: now.addingTimeInterval(-600), isUp: true), now: now),
            .up)
        let paused = makeTarget(intervalMinutes: 5, enabled: false)
        XCTAssertEqual(
            UptimeConditionResolver.condition(
                target: paused,
                lastCheck: check(paused, at: now.addingTimeInterval(-60), isUp: false), now: now),
            .paused)
    }

    func testPeriodSummaryFiltersChecksAndLeavesEmptyPeriodWithoutValues() {
        let target = makeTarget(intervalMinutes: 5)
        let checks = [
            check(target, at: now.addingTimeInterval(-2 * 24 * 3600), isUp: false),
            check(target, at: now.addingTimeInterval(-3600), isUp: true, latency: 10),
            check(target, at: now.addingTimeInterval(-1800), isUp: false),
            check(target, at: now.addingTimeInterval(-60), isUp: true, latency: 30),
        ]
        let day = UptimePeriodSummary(checks: checks, period: .day, now: now)
        XCTAssertEqual(day.checks.count, 3)
        XCTAssertEqual(day.uptimePercent ?? 0, 200 / 3, accuracy: 0.001)
        XCTAssertEqual(day.averageLatencyMilliseconds ?? 0, 20, accuracy: 0.001)
        XCTAssertEqual(day.outageCount, 1)
        XCTAssertFalse(day.isEmpty)
        XCTAssertTrue(day.uptimeTitle.contains("Day"))

        let week = UptimePeriodSummary(checks: checks, period: .week, now: now)
        XCTAssertEqual(week.checks.count, 4)
        XCTAssertEqual(week.uptimePercent ?? 0, 50, accuracy: 0.001)
        XCTAssertEqual(week.outageCount, 2)

        let empty = UptimePeriodSummary(
            checks: [check(target, at: now.addingTimeInterval(-2 * 24 * 3600), isUp: false)],
            period: .day, now: now)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertNil(empty.uptimePercent)
        XCTAssertNil(empty.averageLatencyMilliseconds)
        XCTAssertNil(empty.outageCount)
        XCTAssertTrue(empty.isEmpty)
    }

    func testSelectionPeriodAndEditingSurviveTabChangeByLivingOnMonitor() {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let first = makeTarget(name: "First")
        let second = makeTarget(name: "Second")
        store.store.save(UptimeStoreSnapshot(targets: [first, second], checks: []))
        let monitor = UptimeMonitor(
            store: store.store, checker: NeverUptimeChecker(), notifier: SilentNotifier(),
            startAutomatically: false)

        XCTAssertEqual(monitor.selectedTarget?.id, first.id)
        monitor.select(second.id)
        monitor.period = .week
        monitor.toggleEditing()
        monitor.toggleSelection(second.id)

        // Returning to the tab reads the same shared monitor state.
        monitor.ensureSelection()
        XCTAssertEqual(monitor.selectedTarget?.id, second.id)
        XCTAssertEqual(monitor.period, .week)
        XCTAssertTrue(monitor.isEditingTargets)
        XCTAssertEqual(monitor.selectedTargetIDs, [second.id])

        let result = monitor.remove(ids: [second.id])
        XCTAssertEqual(result.removed, 1)
        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(monitor.targets.map(\.id), [first.id])
        XCTAssertEqual(monitor.selectedTarget?.id, first.id)
        XCTAssertTrue(monitor.selectedTargetIDs.isEmpty)
        XCTAssertEqual(monitor.period, .week)
    }

    func testFailedRemovalIsRolledBackAndReportsTheError() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-uptime-fail-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        // A directory where the store file should be makes every write fail.
        try? FileManager.default.createDirectory(
            at: directory.appendingPathComponent("uptime.json"), withIntermediateDirectories: true)
        let store = UptimeStore(directory: directory)
        let target = makeTarget(name: "One")
        let monitor = UptimeMonitor(
            store: store, checker: NeverUptimeChecker(), notifier: SilentNotifier(),
            startAutomatically: false)
        // Starter targets may be seeded when the store cannot be read; keep
        // the target under test in memory.
        monitor.add(target, checkImmediately: false)
        let before = monitor.targets
        monitor.errorMessage = nil

        let result = monitor.remove(ids: [target.id])

        XCTAssertEqual(result.removed, 0)
        XCTAssertEqual(result.requested, 1)
        XCTAssertFalse(result.succeeded)
        XCTAssertNotNil(result.errorMessage)
        XCTAssertEqual(monitor.targets, before)
        XCTAssertEqual(monitor.lastRemovalResult, result)
        XCTAssertNotNil(monitor.errorMessage)
    }

    // MARK: - Route monitor

    func testRoutePresentationKeepsActiveTargetAndReportsMissingValues() {
        let samples = [
            RouteSample(
                at: now.addingTimeInterval(-120),
                hops: [RouteHopSample(hop: 1, address: "10.0.0.1", latencyMilliseconds: 5)]),
            RouteSample(
                at: now.addingTimeInterval(-60),
                hops: [RouteHopSample(hop: 1, address: nil, latencyMilliseconds: nil)]),
        ]
        let presentation = RouteMonitorPresentation(
            activeTarget: "old.example", draftTarget: "new.example", samples: samples)
        XCTAssertTrue(presentation.isShowingAnotherTargetThanDraft)
        XCTAssertEqual(presentation.activeTarget, "old.example")
        XCTAssertEqual(presentation.stats.count, 1)
        XCTAssertEqual(presentation.worstLossPercent ?? 0, 50, accuracy: 0.001)
        XCTAssertFalse(presentation.hasUnknownLoss)
        XCTAssertNil(presentation.latestLatencyMilliseconds)
        XCTAssertEqual(presentation.windowDuration ?? 0, 60, accuracy: 0.001)
        XCTAssertTrue(presentation.windowText?.contains("1 min") == true)
        XCTAssertEqual(
            presentation.legend.map(\.kind), [.fast, .slow, .noReply, .unknown])
        XCTAssertEqual(presentation.legend.last?.label, "Unknown")

        let empty = RouteMonitorPresentation(
            activeTarget: "old.example", draftTarget: "old.example", samples: [])
        XCTAssertFalse(empty.isShowingAnotherTargetThanDraft)
        XCTAssertNil(empty.worstLossPercent)
        XCTAssertNil(empty.windowStart)
        XCTAssertNil(empty.windowText)
        XCTAssertFalse(empty.hasUnknownLoss)
    }

    func testEventsBelongToTheirTargetAndStopKeepsTheSeries() {
        let defaults = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuite) }
        let monitor = RouteMonitor(
            traceroute: NeverTraceroute(), post: { _, _, _ in }, defaults: defaults)
        monitor.start(host: "a.example")
        XCTAssertEqual(monitor.target, "a.example")

        let baseline = routeReport([("10.0.0.1", 1.0), ("10.0.0.2", 2.0)])
        let changed = routeReport([("10.0.0.1", 1.0), ("10.0.0.9", 2.0)])
        monitor.ingest(baseline, at: now)
        monitor.ingest(changed, at: now.addingTimeInterval(10))
        monitor.ingest(changed, at: now.addingTimeInterval(20))

        XCTAssertEqual(monitor.routeChanges.count, 1)
        XCTAssertEqual(monitor.eventTarget, "a.example")
        let presentation = RouteMonitorPresentation(
            activeTarget: monitor.target, draftTarget: "b.example", samples: monitor.samples)
        XCTAssertTrue(presentation.isShowingAnotherTargetThanDraft)

        monitor.stop()
        XCTAssertFalse(monitor.isRunning)
        XCTAssertEqual(monitor.samples.count, 3)
        XCTAssertEqual(monitor.eventTarget, "a.example")
        XCTAssertEqual(monitor.routeChanges.count, 1)

        // A draft change alone must not relabel the stored series or events.
        monitor.start(host: "b.example")
        XCTAssertEqual(monitor.target, "b.example")
        XCTAssertTrue(monitor.samples.isEmpty)
        XCTAssertTrue(monitor.routeChanges.isEmpty)
        XCTAssertNil(monitor.eventTarget)
        monitor.stop()
    }

    func testRoutePolicyPersistsWhenTheViewLeaves() {
        let defaults = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: defaultsSuite) }
        let first = RouteMonitor(
            traceroute: NeverTraceroute(), post: { _, _, _ in }, defaults: defaults)
        first.settings = RouteMonitorSettings(
            latencyThresholdMilliseconds: 240, lossThresholdPercent: 40,
            notifyOnRouteChange: false, notifyOnThreshold: true)
        first.setPanelVisible(false)
        first.setApplicationActive(false)

        let second = RouteMonitor(
            traceroute: NeverTraceroute(), post: { _, _, _ in }, defaults: defaults)
        XCTAssertEqual(second.settings.latencyThresholdMilliseconds, 240)
        XCTAssertEqual(second.settings.lossThresholdPercent, 40)
        XCTAssertFalse(second.settings.notifyOnRouteChange)
        XCTAssertTrue(second.settings.notifyOnThreshold)
        XCTAssertFalse(second.isRunning)
    }

    // MARK: - Fixtures

    private let defaultsSuite = "LanFiTests.RouteMonitor.\(UUID().uuidString)"

    private func isolatedDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: defaultsSuite)!
        defaults.removePersistentDomain(forName: defaultsSuite)
        return defaults
    }

    private func makeTarget(
        name: String = "API", intervalMinutes: Int = 5, enabled: Bool = true
    ) -> UptimeTarget {
        UptimeTarget(
            name: name, address: "https://example.com", kind: .http,
            intervalMinutes: intervalMinutes, enabled: enabled)
    }

    private func check(
        _ target: UptimeTarget, at date: Date, isUp: Bool, latency: Double? = nil
    ) -> UptimeCheck {
        UptimeCheck(
            targetID: target.id, at: date, isUp: isUp,
            latencyMilliseconds: latency, detail: isUp ? "HTTP 200" : "timeout")
    }

    private func temporaryStore() -> (store: UptimeStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-uptime-\(UUID().uuidString)", isDirectory: true)
        return (UptimeStore(directory: directory), directory)
    }

    private func routeReport(_ hops: [(String, Double)]) -> MTRReport {
        MTRReport(
            host: "target", rounds: 1, startedAt: now,
            hops: hops.enumerated().map { index, item in
                MTRHop(
                    hop: index + 1, address: item.0, hostname: nil, sent: 1, received: 1,
                    lastMilliseconds: item.1, bestMilliseconds: item.1,
                    worstMilliseconds: item.1, averageMilliseconds: item.1,
                    jitterMilliseconds: nil)
            })
    }
}

private actor NeverUptimeChecker: UptimeChecking {
    func check(_ target: UptimeTarget) async -> UptimeCheck {
        UptimeCheck(targetID: target.id, isUp: true, latencyMilliseconds: 1, detail: "test")
    }
}

private actor SilentNotifier: UserNotifying {
    func notify(title: String, body: String) async {}
}

private final class NeverTraceroute: TracerouteRunning, @unchecked Sendable {
    func trace(
        host: String, maxHops: Int, waitSeconds: Int, probes: Int, resolveNames: Bool
    ) async throws -> TracerouteReport {
        try await Task.sleep(nanoseconds: 60_000_000_000)
        return TracerouteReport(host: host, hops: [], startedAt: Date())
    }
}
