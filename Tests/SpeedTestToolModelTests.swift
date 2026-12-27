import XCTest

@MainActor
final class SpeedTestToolModelTests: XCTestCase {
    private actor ControlledRunner {
        private(set) var calls = 0
        private var pending: [Int: CheckedContinuation<ThroughputReport, Error>] = [:]

        func run() async throws -> ThroughputReport {
            calls += 1
            let index = calls
            return try await withCheckedThrowingContinuation { pending[index] = $0 }
        }

        func complete(_ index: Int, download: Double, testedAt: Date = Date()) {
            guard let continuation = pending.removeValue(forKey: index) else { return }
            continuation.resume(
                returning: ThroughputReport(
                    downloadMbps: download, uploadMbps: 10, latencyMilliseconds: 5,
                    responsiveness: 500, testedAt: testedAt))
        }

        func fail(_ index: Int, _ error: Error) {
            guard let continuation = pending.removeValue(forKey: index) else { return }
            continuation.resume(throwing: error)
        }
    }

    private final class NetworkBox: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [SpeedTestNetwork?]

        init(_ values: [SpeedTestNetwork?]) {
            self.values = values
        }

        func next() -> SpeedTestNetwork? {
            lock.lock()
            defer { lock.unlock() }
            if values.count > 1 { return values.removeFirst() }
            return values.first ?? nil
        }
    }

    private final class ClockBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Date

        init(_ value: Date) {
            self.value = value
        }

        var now: Date {
            get {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
            set {
                lock.lock()
                value = newValue
                lock.unlock()
            }
        }
    }

    private func makeDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-model-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "SpeedTestToolModelTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<600 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    private func makeModel(
        runner: ControlledRunner,
        directory: URL,
        defaults: UserDefaults,
        network: NetworkBox = NetworkBox([nil]),
        clock: ClockBox = ClockBox(Date())
    ) -> SpeedTestToolModel {
        SpeedTestToolModel(
            runner: { try await runner.run() },
            network: { network.next() },
            historyStore: ThroughputHistoryStore(directory: directory),
            defaults: defaults,
            clock: { clock.now },
            schedulerEnabled: false
        )
    }

    func testDoubleRunSpawnsOneRunnerCall() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        XCTAssertTrue(model.isRunning)
        XCTAssertFalse(model.run())
        let secondMeasure = await model.measure()
        XCTAssertFalse(secondMeasure)
        while await runner.calls < 1 { await Task.yield() }
        let calls = await runner.calls
        XCTAssertEqual(calls, 1)

        await runner.complete(1, download: 100)
        await waitUntil { !model.isRunning }
        XCTAssertEqual(model.report?.downloadMbps, 100)
    }

    func testClearDuringRunDropsLateResultAndHistory() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        model.clear()
        XCTAssertFalse(model.isRunning)
        XCTAssertNil(model.report)

        await runner.complete(1, download: 555)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertNil(model.report)
        XCTAssertTrue(model.history.isEmpty)
        XCTAssertTrue(ThroughputHistoryStore(directory: directory).load().isEmpty)
        XCTAssertFalse(model.isRunning)
    }

    func testCancelKeepsPreviousReportAndSkipsHistory() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        await runner.complete(1, download: 100)
        await waitUntil { !model.isRunning && model.report?.downloadMbps == 100 }
        XCTAssertEqual(model.history.count, 1)

        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }
        model.cancel()
        XCTAssertFalse(model.isRunning)
        XCTAssertEqual(model.report?.downloadMbps, 100)

        await runner.complete(2, download: 999)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(model.report?.downloadMbps, 100)
        XCTAssertEqual(model.history.count, 1)
        XCTAssertNil(model.errorMessage)
    }

    func testLateSuccessFromStoppedRunIsIgnoredAfterNewRun() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        model.cancel()
        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }

        await runner.complete(2, download: 200)
        await waitUntil { !model.isRunning && model.report?.downloadMbps == 200 }
        await runner.complete(1, download: 55)
        for _ in 0..<50 { await Task.yield() }

        XCTAssertEqual(model.report?.downloadMbps, 200)
        XCTAssertEqual(model.history.count, 1)
        XCTAssertEqual(model.history.last?.report.downloadMbps, 200)
        XCTAssertEqual(ThroughputHistoryStore(directory: directory).load().count, 1)
    }

    func testLateFailureFromStoppedRunDoesNotTouchNewRun() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        model.cancel()
        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }

        await runner.complete(2, download: 150)
        await waitUntil { !model.isRunning && model.report?.downloadMbps == 150 }
        await runner.fail(
            1, NSError(domain: "t", code: 1, userInfo: [NSLocalizedDescriptionKey: "late failure"]))
        for _ in 0..<50 { await Task.yield() }

        XCTAssertEqual(model.report?.downloadMbps, 150)
        XCTAssertEqual(model.history.count, 1)
        XCTAssertNil(model.errorMessage)
    }

    func testFailureKeepsPreviousReportAndWritesNoHistory() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let model = makeModel(runner: runner, directory: directory, defaults: defaults)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        await runner.complete(1, download: 101)
        await waitUntil { !model.isRunning && model.report?.downloadMbps == 101 }

        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }
        await runner.fail(
            2, NSError(domain: "t", code: 2, userInfo: [NSLocalizedDescriptionKey: "boom"]))
        await waitUntil { !model.isRunning }
        XCTAssertEqual(model.errorMessage, "boom")
        XCTAssertEqual(model.report?.downloadMbps, 101)
        XCTAssertEqual(model.history.count, 1)
    }

    func testNetworkChangeDuringRunDropsAttribution() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let home = SpeedTestNetwork(
            ssid: "Home", bssid: "AA:BB:CC:DD:EE:01", interface: "en0", band: .band5, channel: 36)
        let office = SpeedTestNetwork(
            ssid: "Office", bssid: "AA:BB:CC:DD:EE:02", interface: "en0", band: .band5, channel: 36)
        let network = NetworkBox([home, office, home, home])
        let model = makeModel(
            runner: runner, directory: directory, defaults: defaults, network: network)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        await runner.complete(1, download: 100)
        await waitUntil { !model.isRunning && model.history.count == 1 }
        XCTAssertNil(model.history.last?.network)

        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }
        await runner.complete(2, download: 200)
        await waitUntil { !model.isRunning && model.history.count == 2 }
        XCTAssertEqual(model.history.last?.network, home)
        XCTAssertEqual(model.history.compactMap(\.network).count, 1)
    }

    func testRecordUsesStartTimeAndReportsSaveFailure() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        var writeIO = LocalJSONFileIO.live
        writeIO.write = { _, _ in throw NSError(domain: "t", code: 7) }
        let store = ThroughputHistoryStore(directory: directory, io: writeIO)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let model = SpeedTestToolModel(
            runner: { try await runner.run() },
            network: { nil },
            historyStore: store,
            defaults: defaults,
            clock: { start },
            schedulerEnabled: false
        )
        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        await runner.complete(1, download: 77, testedAt: Date(timeIntervalSince1970: 1_700_000_500))
        await waitUntil { !model.isRunning && model.history.count == 1 }
        XCTAssertEqual(model.history.last?.testedAt, start)
        XCTAssertNotNil(model.historyMessage)
    }

    func testClearHistoryIsForbiddenDuringActiveRun() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let store = ThroughputHistoryStore(directory: directory)
        let old = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 10, uploadMbps: 5, latencyMilliseconds: 2, responsiveness: 100,
                testedAt: Date(timeIntervalSince1970: 1_000)),
            network: nil)
        XCTAssertTrue(store.save([old]))
        let model = SpeedTestToolModel(
            runner: { try await runner.run() },
            network: { nil },
            historyStore: store,
            defaults: defaults,
            clock: { Date() },
            schedulerEnabled: false
        )
        XCTAssertEqual(model.history.count, 1)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        model.clearHistory()
        XCTAssertEqual(model.history.count, 1)

        await runner.complete(1, download: 200)
        await waitUntil { !model.isRunning && model.history.count == 2 }
    }

    func testResultContextShowsNetworkDateAndPreviousState() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = ClockBox(start)
        let home = SpeedTestNetwork(
            ssid: "Home", bssid: "AA:BB:CC:DD:EE:01", interface: "en0", band: .band5, channel: 36)
        let runner = ControlledRunner()
        let model = makeModel(
            runner: runner, directory: directory, defaults: defaults,
            network: NetworkBox([home]), clock: clock)

        XCTAssertNil(model.resultContext())
        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        XCTAssertNotNil(model.runningStartedAt)
        await runner.complete(1, download: 100, testedAt: start.addingTimeInterval(999))
        await waitUntil { !model.isRunning && model.report?.downloadMbps == 100 }
        XCTAssertNil(model.runningStartedAt)

        let current = model.resultContext()
        XCTAssertEqual(current?.source, .current)
        XCTAssertEqual(current?.testedAt, start)
        XCTAssertEqual(current?.network, home)
        XCTAssertEqual(current?.ageSeconds, 0)
        XCTAssertEqual(current?.apDetail, home.connectionDetail)

        clock.now = start.addingTimeInterval(120)
        XCTAssertEqual(model.resultContext()?.ageSeconds ?? -1, 120, accuracy: 0.001)

        XCTAssertTrue(model.run())
        while await runner.calls < 2 { await Task.yield() }
        let previous = model.resultContext()
        XCTAssertEqual(previous?.source, .previous)
        XCTAssertTrue(previous?.isPrevious == true)
        XCTAssertEqual(previous?.network, home)
        model.cancel()
        XCTAssertEqual(model.resultContext()?.source, .current)
        await runner.complete(2, download: 999)
        for _ in 0..<20 { await Task.yield() }
    }

    func testSavedHistoryResultIsMarkedSavedAndKeepsNetwork() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        let office = SpeedTestNetwork(
            ssid: "Office", bssid: "AA:BB:CC:DD:EE:02", interface: "en0", band: .band5,
            channel: 44)
        let old = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 90, uploadMbps: nil, latencyMilliseconds: 8,
                responsiveness: nil, testedAt: at),
            network: office)
        let store = ThroughputHistoryStore(directory: directory)
        XCTAssertTrue(store.save([old]))
        let clock = ClockBox(at.addingTimeInterval(600))
        let model = SpeedTestToolModel(
            runner: { try await ControlledRunner().run() },
            network: { nil },
            historyStore: store,
            defaults: defaults,
            clock: { clock.now },
            schedulerEnabled: false
        )

        XCTAssertEqual(model.report?.downloadMbps, 90)
        XCTAssertNil(model.historyNotice)
        let context = model.resultContext()
        XCTAssertEqual(context?.source, .saved)
        XCTAssertEqual(context?.network, office)
        XCTAssertEqual(context?.testedAt, at)
        XCTAssertEqual(context?.ageSeconds ?? -1, 600, accuracy: 0.001)
        XCTAssertNil(model.report?.uploadMbps)
        XCTAssertNil(model.report?.bufferbloatGrade)
        XCTAssertTrue(model.history[0].network == office)
    }

    func testHistorySelectionPersistsAcrossRunsAndClearReportsResult() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let home = SpeedTestNetwork(ssid: "Home", bssid: "AA:BB:CC:DD:EE:01")
        let office = SpeedTestNetwork(ssid: "Office", bssid: "AA:BB:CC:DD:EE:02")
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        let store = ThroughputHistoryStore(directory: directory)
        XCTAssertTrue(
            store.save([
                ThroughputMeasurement(
                    report: ThroughputReport(
                        downloadMbps: 50, uploadMbps: 10, latencyMilliseconds: 5,
                        responsiveness: 500, testedAt: at),
                    network: home),
                ThroughputMeasurement(
                    report: ThroughputReport(
                        downloadMbps: 80, uploadMbps: 20, latencyMilliseconds: 6,
                        responsiveness: 700, testedAt: at.addingTimeInterval(60)),
                    network: office),
            ]))
        let runner = ControlledRunner()
        let model = SpeedTestToolModel(
            runner: { try await runner.run() },
            network: { home },
            historyStore: store,
            defaults: defaults,
            clock: { at.addingTimeInterval(120) },
            schedulerEnabled: false
        )

        let homeKey = model.networkGroups.first { $0.network.bssid == home.bssid }!.id
        let officeKey = model.networkGroups.first { $0.network.bssid == office.bssid }!.id
        model.selectHistoryNetwork(officeKey)
        XCTAssertEqual(model.effectiveHistoryNetworkKey, officeKey)
        XCTAssertEqual(model.measurements(forNetwork: model.effectiveHistoryNetworkKey).count, 1)

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        await runner.complete(1, download: 120)
        await waitUntil { !model.isRunning && model.history.count == 3 }
        XCTAssertEqual(model.effectiveHistoryNetworkKey, officeKey)
        XCTAssertEqual(model.history.count, 3)

        model.selectHistoryNetwork("missing-group")
        XCTAssertNil(model.effectiveHistoryNetworkKey)
        XCTAssertEqual(model.measurements(forNetwork: model.effectiveHistoryNetworkKey).count, 3)

        model.selectHistoryNetwork(homeKey)
        model.clearHistory()
        XCTAssertTrue(model.history.isEmpty)
        XCTAssertNil(model.report)
        XCTAssertNil(model.selectedHistoryNetworkKey)
        XCTAssertNil(model.effectiveHistoryNetworkKey)
        XCTAssertEqual(model.lastClearedHistoryCount, 3)
        XCTAssertNotNil(model.historyNotice)
        XCTAssertNil(model.historyMessage)
    }

    func testClearHistoryFailureKeepsHistorySelectionAndReportsError() {
        struct InjectedFailure: Error {}
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let home = SpeedTestNetwork(ssid: "Home", bssid: "AA:BB:CC:DD:EE:01")
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        let store = ThroughputHistoryStore(directory: directory)
        XCTAssertTrue(
            store.save([
                ThroughputMeasurement(
                    report: ThroughputReport(
                        downloadMbps: 50, uploadMbps: 10, latencyMilliseconds: 5,
                        responsiveness: 500, testedAt: at),
                    network: home)
            ]))
        var deleteIO = LocalJSONFileIO.live
        deleteIO.remove = { _ in throw InjectedFailure() }
        let failingStore = ThroughputHistoryStore(directory: directory, io: deleteIO)
        let model = SpeedTestToolModel(
            runner: { try await ControlledRunner().run() },
            network: { nil },
            historyStore: failingStore,
            defaults: defaults,
            clock: { at.addingTimeInterval(10) },
            schedulerEnabled: false
        )
        let key = model.networkGroups.first!.id
        model.selectHistoryNetwork(key)
        XCTAssertEqual(model.history.count, 1)

        model.clearHistory()
        XCTAssertEqual(model.history.count, 1)
        XCTAssertEqual(model.selectedHistoryNetworkKey, key)
        XCTAssertEqual(model.effectiveHistoryNetworkKey, key)
        XCTAssertNotNil(model.report)
        XCTAssertNotNil(model.historyMessage)
        XCTAssertNil(model.historyNotice)
        XCTAssertNil(model.lastClearedHistoryCount)
    }

    func testScheduleOffAndNextRunAreSeparate() {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = SpeedTestToolModel(
            runner: { try await ControlledRunner().run() },
            network: { nil },
            historyStore: ThroughputHistoryStore(directory: directory),
            defaults: defaults,
            clock: { Date(timeIntervalSince1970: 1_700_000_000) },
            schedulerEnabled: false
        )
        XCTAssertEqual(model.schedule, .off)
        XCTAssertTrue(model.scheduleState.isOff)
        XCTAssertNil(model.nextRun)
        XCTAssertFalse(model.scheduleState.showsNextRun)

        model.schedule = .hourly
        XCTAssertFalse(model.scheduleState.isOff)
        XCTAssertNotNil(model.nextRun)
        XCTAssertTrue(model.scheduleState.showsNextRun)
    }

    func testInternetMeasureAndScheduledRunShareOneSlotAndOneRecord() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = ClockBox(start)
        let runner = ControlledRunner()
        let model = makeModel(
            runner: runner, directory: directory, defaults: defaults, clock: clock)
        model.schedule = .hourly

        XCTAssertTrue(model.run())
        while await runner.calls < 1 { await Task.yield() }
        let measured = await model.measure()
        XCTAssertFalse(measured)
        XCTAssertFalse(model.runScheduledIfDue(now: start))
        await runner.complete(1, download: 100)
        await waitUntil { !model.isRunning && model.history.count == 1 }
        XCTAssertEqual(model.report?.downloadMbps, 100)

        clock.now = start.addingTimeInterval(3_600)
        XCTAssertTrue(model.runScheduledIfDue(now: clock.now))
        while await runner.calls < 2 { await Task.yield() }
        let secondMeasure = await model.measure()
        XCTAssertFalse(secondMeasure)
        await runner.complete(2, download: 200)
        await waitUntil { model.report?.downloadMbps == 200 }
        XCTAssertEqual(model.history.count, 2)
    }

    func testFailedScheduledAttemptWaitsBeforeRetry() async {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let runner = ControlledRunner()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = ClockBox(start)
        let model = makeModel(
            runner: runner, directory: directory, defaults: defaults, clock: clock)
        model.schedule = .hourly

        XCTAssertTrue(model.runScheduledIfDue(now: start))
        while await runner.calls < 1 { await Task.yield() }
        XCTAssertEqual(model.lastAttemptAt, start)
        XCTAssertEqual(model.nextRun, start.addingTimeInterval(3600))
        await runner.fail(
            1, NSError(domain: "t", code: 3, userInfo: [NSLocalizedDescriptionKey: "no network"]))
        await waitUntil { !model.isRunning }
        XCTAssertNil(model.report)
        XCTAssertTrue(model.history.isEmpty)

        XCTAssertFalse(model.runScheduledIfDue(now: start.addingTimeInterval(61)))
        let callsAfterFailure = await runner.calls
        XCTAssertEqual(callsAfterFailure, 1)

        clock.now = start.addingTimeInterval(3600)
        XCTAssertTrue(model.runScheduledIfDue(now: clock.now))
        while await runner.calls < 2 { await Task.yield() }
        XCTAssertFalse(model.runScheduledIfDue(now: clock.now.addingTimeInterval(1)))
        model.cancel()
        await runner.complete(2, download: 1)
        for _ in 0..<20 { await Task.yield() }
    }
}
