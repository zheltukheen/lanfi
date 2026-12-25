import XCTest

final class SpeedTestHistoryTests: XCTestCase {
    func testDashboardOnlyUsesMeasurementsFromTheConnectedNetwork() {
        let current = makeNetwork(ssid: "Home")
        let other = measurement(down: 90, network: SpeedTestNetwork(ssid: "Office", bssid: nil))
        let unknown = measurement(down: 50, network: nil)
        let home = measurement(down: 20, network: SpeedTestNetwork(ssid: "Home", bssid: nil))
        XCTAssertNil(SpeedTestHistoryIndex.latest(on: current, in: [other, unknown]))
        XCTAssertEqual(SpeedTestHistoryIndex.latest(on: current, in: [home, other, unknown]), home.report)
        let hidden = makeNetwork(bssid: "AB:CD:EF:01:23:45", ssid: "")
        let sample = measurement(down: 5, network: SpeedTestNetwork(ssid: "", bssid: "ab:cd:ef:01:23:45"))
        XCTAssertEqual(SpeedTestHistoryIndex.latest(on: hidden, in: [sample, unknown]), sample.report)
    }

    func testScheduleDueLogic() {
        let now = Date()
        XCTAssertFalse(SpeedTestSchedule.off.isDue(lastRun: nil, now: now))
        XCTAssertTrue(SpeedTestSchedule.hourly.isDue(lastRun: nil, now: now))
        XCTAssertTrue(
            SpeedTestSchedule.hourly.isDue(
                lastRun: now.addingTimeInterval(-3601), now: now))
        XCTAssertFalse(
            SpeedTestSchedule.hourly.isDue(
                lastRun: now.addingTimeInterval(-3599), now: now))
        XCTAssertTrue(
            SpeedTestSchedule.daily.isDue(
                lastRun: now.addingTimeInterval(-24 * 3600 - 1), now: now))
    }

    func testNextRun() {
        let last = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(
            SpeedTestSchedule.hourly.nextRun(after: last)!,
            last.addingTimeInterval(3600))
        XCTAssertNil(SpeedTestSchedule.off.nextRun(after: last))
    }

    func testStoreRoundTripTrimsToLimit() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ThroughputHistoryStore(directory: directory, limit: 2)
        let reports = (0..<3).map { index in
            ThroughputMeasurement(
                report: ThroughputReport(
                    downloadMbps: Double(index),
                    uploadMbps: 10,
                    latencyMilliseconds: 5,
                    responsiveness: 500,
                    testedAt: Date(timeIntervalSince1970: 1_000 + Double(index))
                ))
        }
        store.save(reports)
        let loaded = store.load()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(loaded.map(\.testedAt), reports.suffix(2).map(\.testedAt))

        store.clear()
        XCTAssertTrue(store.load().isEmpty)
    }

    func testMeasurementGrade() {
        let measurement = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 100,
                uploadMbps: 20,
                latencyMilliseconds: 10,
                responsiveness: 1_200,
                testedAt: Date()
            ))
        XCTAssertEqual(measurement.bufferbloatGrade, "A")
    }

    func testLegacyMeasurementWithoutNetworkStillDecodes() throws {
        let measurement = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 100,
                uploadMbps: 20,
                latencyMilliseconds: 10,
                responsiveness: 1_200,
                testedAt: Date(timeIntervalSince1970: 1_000)),
            network: SpeedTestNetwork(ssid: "Office", bssid: "AA:BB:CC:DD:EE:FF"))
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(measurement))
                as? [String: Any])
        object.removeValue(forKey: "network")
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(ThroughputMeasurement.self, from: legacy)
        XCTAssertNil(decoded.network)
        XCTAssertEqual(decoded.report.downloadMbps, 100)
    }

    func testStoreRoundTripKeepsNetwork() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-network-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let network = SpeedTestNetwork(ssid: "Home", bssid: "11:22:33:44:55:66")
        let store = ThroughputHistoryStore(directory: directory)
        store.save([measurement(down: 90, network: network)])

        XCTAssertEqual(store.load().first?.network, network)
    }

    func testGroupsAreNewestFirstAndKeepOneEntryPerSSID() {
        let office = SpeedTestNetwork(ssid: "Office", bssid: "AA:AA:AA:AA:AA:AA")
        let officeOtherRadio = SpeedTestNetwork(ssid: "Office", bssid: "BB:BB:BB:BB:BB:BB")
        let home = SpeedTestNetwork(ssid: "Home", bssid: "CC:CC:CC:CC:CC:CC")
        let now = Date(timeIntervalSince1970: 10_000)

        let groups = SpeedTestHistoryIndex.groups([
            measurement(down: 100, at: now.addingTimeInterval(-3_600), network: office),
            measurement(down: 200, at: now, network: officeOtherRadio),
            measurement(down: 50, at: now.addingTimeInterval(-7_200), network: home),
            measurement(down: 999, at: now, network: nil),
        ])

        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups.first?.network.displayName, "Office")
        XCTAssertEqual(groups.first?.testCount, 1)
        XCTAssertEqual(groups.first?.latest?.report.downloadMbps, 200)
        // Two APs with the same SSID stay separate by BSSID and still share
        // the network-level key.
        XCTAssertEqual(office.networkKey, officeOtherRadio.networkKey)
        XCTAssertEqual(groups.map(\.network.apKey).contains(office.apKey), true)
        XCTAssertEqual(groups.map(\.network.apKey).contains(officeOtherRadio.apKey), true)
    }

    func testTwoAPsWithSameSSIDAndDifferentBandDoNotShareLatest() {
        let current = makeNetwork(bssid: "AA:AA:AA:AA:AA:AA", ssid: "Office", band: .band5)
        let otherBand = measurement(
            down: 50,
            network: SpeedTestNetwork(
                ssid: "Office", bssid: "AA:AA:AA:AA:AA:AA", interface: "en0", band: .band24))
        let sameBand = measurement(
            down: 400,
            network: SpeedTestNetwork(
                ssid: "Office", bssid: "AA:AA:AA:AA:AA:AA", interface: "en0", band: .band5))
        XCTAssertNil(SpeedTestHistoryIndex.latest(on: current, in: [otherBand]))
        XCTAssertEqual(
            SpeedTestHistoryIndex.latest(on: current, in: [otherBand, sameBand]),
            sameBand.report)
    }

    func testLegacyRecordWithoutBSSIDAndStaleAge() {
        let network = makeNetwork(bssid: "AA:BB:CC:DD:EE:01", ssid: "Home")
        let now = Date(timeIntervalSince1970: 1_000_000)
        let old = measurement(
            down: 20, at: now.addingTimeInterval(-7 * 24 * 3600),
            network: SpeedTestNetwork(ssid: "Home", bssid: nil))
        let match = SpeedTestHistoryIndex.latestMatch(on: network, in: [old], now: now)
        XCTAssertNotNil(match)
        XCTAssertTrue(match?.isStale == true)
        let fresh = measurement(
            down: 30, at: now,
            network: SpeedTestNetwork(ssid: "Home", bssid: "AA:BB:CC:DD:EE:01"))
        XCTAssertEqual(SpeedTestHistoryIndex.latest(on: network, in: [fresh]), fresh.report)
        let otherAP = measurement(
            down: 40, at: now,
            network: SpeedTestNetwork(ssid: "Home", bssid: "AA:BB:CC:DD:EE:09"))
        XCTAssertEqual(
            SpeedTestHistoryIndex.latestMatch(on: network, in: [fresh, otherAP], now: now)?.report, fresh.report)
    }

    func testFilteringByNetworkReturnsNewestFirst() {
        let network = SpeedTestNetwork(ssid: "Office", bssid: nil)
        let other = SpeedTestNetwork(ssid: "Home", bssid: nil)
        let now = Date(timeIntervalSince1970: 10_000)
        let history = [
            measurement(down: 10, at: now.addingTimeInterval(-60), network: network),
            measurement(down: 20, at: now, network: network),
            measurement(down: 30, at: now, network: other),
        ]

        let filtered = SpeedTestHistoryIndex.measurements(history, for: network.key)
        XCTAssertEqual(filtered.map { $0.report.downloadMbps }, [20, 10])
        XCTAssertEqual(
            SpeedTestHistoryIndex.measurements(history, for: nil).count, 3)
    }

    func testMissingAndLegacyEmptyFixturesReadWithoutError() throws {
        struct InjectedFailure: Error {}
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-fixture-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("speed-tests.json")

        let missing = ThroughputHistoryStore(directory: directory).loadResult()
        XCTAssertTrue(missing.items.isEmpty)
        XCTAssertNil(missing.error)
        XCTAssertEqual(missing.unreadCount, 0)

        try Data("[]".utf8).write(to: file)
        let emptyStore = ThroughputHistoryStore(directory: directory)
        let empty = emptyStore.loadResult()
        XCTAssertTrue(empty.items.isEmpty)
        XCTAssertNil(empty.error)
        XCTAssertEqual(empty.unreadCount, 0)
        XCTAssertTrue(emptyStore.save([measurement(down: 10, network: nil)]))
        XCTAssertTrue(
            try String(contentsOf: file, encoding: .utf8).contains("\"schemaVersion\""))
    }

    func testTruncatedAndUnsupportedFilesAreNotOverwritten() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-fixture-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("speed-tests.json")

        let damaged = Data("[{\"id\":".utf8)
        try damaged.write(to: file)
        let damagedStore = ThroughputHistoryStore(directory: directory)
        let damagedResult = damagedStore.loadResult()
        XCTAssertEqual(damagedResult.unreadCount, 1)
        guard case .invalidJSON = damagedResult.error else {
            return XCTFail("Expected invalidJSON, got \(String(describing: damagedResult.error))")
        }
        XCTAssertFalse(damagedStore.save([measurement(down: 10, network: nil)]))
        XCTAssertEqual(damagedStore.lastError, .unreadableFileNotOverwritten)
        XCTAssertEqual(try Data(contentsOf: file), damaged)

        let future = Data("{\"schemaVersion\":7,\"payload\":[]}".utf8)
        try future.write(to: file)
        let futureStore = ThroughputHistoryStore(directory: directory)
        let futureResult = futureStore.loadResult()
        XCTAssertEqual(futureResult.error, .unsupportedVersion(found: 7, supported: 1))
        XCTAssertEqual(futureResult.unreadCount, 1)
        XCTAssertFalse(futureStore.save([]))
        XCTAssertEqual(try Data(contentsOf: file), future)
    }

    func testReadWriteAndDeleteFailuresAreReported() throws {
        struct InjectedFailure: Error {}
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-speed-fixture-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        var readIO = LocalJSONFileIO.live
        readIO.exists = { _ in true }
        readIO.read = { _ in throw InjectedFailure() }
        let readStore = ThroughputHistoryStore(directory: directory, io: readIO)
        let readResult = readStore.loadResult()
        XCTAssertEqual(readResult.unreadCount, 1)
        guard case .readFailed = readResult.error else {
            return XCTFail("Expected readFailed, got \(String(describing: readResult.error))")
        }

        var writeIO = LocalJSONFileIO.live
        writeIO.write = { _, _ in throw InjectedFailure() }
        let writeStore = ThroughputHistoryStore(directory: directory, io: writeIO)
        XCTAssertFalse(writeStore.save([measurement(down: 10, network: nil)]))
        guard case .writeFailed = writeStore.lastError else {
            return XCTFail("Expected writeFailed, got \(String(describing: writeStore.lastError))")
        }

        try Data("[]".utf8).write(
            to: directory.appendingPathComponent("speed-tests.json"))
        var deleteIO = LocalJSONFileIO.live
        deleteIO.remove = { _ in throw InjectedFailure() }
        let deleteStore = ThroughputHistoryStore(directory: directory, io: deleteIO)
        XCTAssertFalse(deleteStore.clear())
        guard case .deleteFailed = deleteStore.lastError else {
            return XCTFail("Expected deleteFailed, got \(String(describing: deleteStore.lastError))")
        }
    }

    private func measurement(
        down: Double, at date: Date = Date(), network: SpeedTestNetwork?
    ) -> ThroughputMeasurement {
        ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: down,
                uploadMbps: 10,
                latencyMilliseconds: 5,
                responsiveness: 500,
                testedAt: date),
            network: network)
    }
}
