import XCTest

final class AnnotationTests: XCTestCase {
    func testAnnotationStoreRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = AnnotationStore(directory: directory)
        var annotation = NetworkAnnotation()
        annotation.alias = "Lobby AP"
        annotation.notes = "Near the reception desk"
        annotation.tags = ["guest", "priority"]
        store.update(annotation, for: "00:1A:2B:11:22:33")
        try store.flush()

        let reloaded = AnnotationStore(directory: directory)
        let loaded = reloaded.annotation(for: "00:1A:2B:11:22:33")
        XCTAssertEqual(loaded.alias, "Lobby AP")
        XCTAssertEqual(loaded.notes, "Near the reception desk")
        XCTAssertEqual(loaded.tags, ["guest", "priority"])
        XCTAssertNotEqual(loaded.updatedAt, .distantPast)
    }

    func testEmptyAnnotationRemovesRecord() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = AnnotationStore(directory: directory)
        var annotation = NetworkAnnotation()
        annotation.alias = "Temporary"
        store.update(annotation, for: "id")
        store.update(NetworkAnnotation(), for: "id")
        XCTAssertTrue(store.annotation(for: "id").isEmpty)
    }

    func testOverlayUpdateNormalizesAndStamps() {
        var overlay = AnnotationOverlay()
        var annotation = NetworkAnnotation()
        annotation.alias = "Lobby"
        overlay.update(annotation, for: "id")
        XCTAssertEqual(overlay.annotation(for: "id").alias, "Lobby")
        XCTAssertNotEqual(overlay.annotation(for: "id").updatedAt, .distantPast)
        overlay.update(NetworkAnnotation(), for: "id")
        XCTAssertTrue(overlay.annotation(for: "id").isEmpty)
    }

    func testOverlayEqualityDetectsEdits() {
        var overlay = AnnotationOverlay()
        var annotation = NetworkAnnotation()
        annotation.alias = "A"
        overlay.update(annotation, for: "id")
        let saved = overlay
        var edited = overlay
        edited.update(annotation, for: "other")
        XCTAssertEqual(overlay, saved)
        XCTAssertNotEqual(edited, saved)
    }

    func testArchiveEditsDoNotTouchLiveStore() throws {
        let liveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-live-\(UUID().uuidString)", isDirectory: true)
        let sessionDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-session-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: liveDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sessionDirectory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: liveDirectory)
            try? FileManager.default.removeItem(at: sessionDirectory)
        }

        let live = AnnotationStore(directory: liveDirectory)
        var home = NetworkAnnotation()
        home.alias = "Дом"
        var work = NetworkAnnotation()
        work.alias = "Работа"
        live.update(home, for: "X")
        live.update(work, for: "Y")
        try live.flush()
        let liveFile = liveDirectory.appendingPathComponent("annotations.json")
        let before = try Data(contentsOf: liveFile)

        let sessions = SessionStore(directory: sessionDirectory)
        let network = makeNetwork(id: "X", ssid: "X")
        var yesterday = NetworkAnnotation()
        yesterday.alias = "Вчера"
        let saved = try sessions.save(
            name: "Archive", networks: [network], annotations: ["X": yesterday])

        var archive = AnnotationOverlay(saved.annotations)
        XCTAssertEqual(archive.annotation(for: "X").alias, "Вчера")
        XCTAssertTrue(archive.annotation(for: "Y").isEmpty)
        var edited = archive.annotation(for: "X")
        edited.alias = "Сегодня"
        archive.update(edited, for: "X")

        let updated = try sessions.update(saved, annotations: archive.values)
        XCTAssertEqual(updated.id, saved.id)
        XCTAssertEqual(updated.createdAt, saved.createdAt)
        XCTAssertEqual(updated.annotations["X"]?.alias, "Сегодня")

        // Opening a second empty archive and returning to live data must leave
        // the permanent annotations untouched, byte for byte.
        let second = AnnotationOverlay()
        XCTAssertTrue(second.values.isEmpty)
        let reloaded = AnnotationStore(directory: liveDirectory)
        XCTAssertEqual(reloaded.annotation(for: "X").alias, "Дом")
        XCTAssertEqual(reloaded.annotation(for: "Y").alias, "Работа")
        XCTAssertEqual(try Data(contentsOf: liveFile), before)

        let afterArchive = try XCTUnwrap(SessionStore(directory: sessionDirectory).sessions().first)
        XCTAssertEqual(afterArchive.networks.first?.id, "X")
        XCTAssertEqual(afterArchive.annotations["X"]?.alias, "Сегодня")
        XCTAssertNil(afterArchive.annotations["Y"])
    }

    private enum TestWriteError: Error { case boom }

    func testFlushWinsOverInFlightDebouncedWrite() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-race-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let firstWriteStarted = DispatchSemaphore(value: 0)
        let releaseFirstWrite = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var writes: [[String: NetworkAnnotation]] = []
        var blockedFirst = false

        let store = AnnotationStore(directory: directory, debounce: .milliseconds(10)) { snapshot, url in
            lock.lock()
            writes.append(snapshot)
            let shouldBlock = !blockedFirst
            if shouldBlock { blockedFirst = true }
            lock.unlock()
            if shouldBlock {
                firstWriteStarted.signal()
                releaseFirstWrite.wait()
            }
            try LocalJSONFile<[String: NetworkAnnotation]>(url: url, dates: .iso8601, pretty: true)
                .write(snapshot)
        }

        func annotation(_ alias: String) -> NetworkAnnotation {
            var value = NetworkAnnotation()
            value.alias = alias
            return value
        }

        store.update(annotation("1"), for: "id")
        XCTAssertEqual(firstWriteStarted.wait(timeout: .now() + 2), .success)
        store.update(annotation("2"), for: "id")
        store.update(NetworkAnnotation(), for: "id")
        store.update(annotation("3"), for: "id")

        let flushDone = DispatchSemaphore(value: 0)
        var flushError: Error?
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try store.flush()
            } catch {
                flushError = error
            }
            flushDone.signal()
        }
        releaseFirstWrite.signal()
        XCTAssertEqual(flushDone.wait(timeout: .now() + 2), .success)
        XCTAssertNil(flushError)

        let loaded = AnnotationStore(directory: directory).annotation(for: "id")
        XCTAssertEqual(loaded.alias, "3")

        lock.lock()
        let recorded = writes
        lock.unlock()
        if let firstThree = recorded.firstIndex(where: { $0["id"]?.alias == "3" }),
            let lastOne = recorded.lastIndex(where: { $0["id"]?.alias == "1" })
        {
            XCTAssertLessThan(lastOne, firstThree)
        }
    }

    func testFlushReportsFailureAndRetriesLatestRevision() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-annotation-fail-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let lock = NSLock()
        var attempts = 0
        var shouldFail = true
        let store = AnnotationStore(directory: directory, debounce: .seconds(60)) { snapshot, url in
            lock.lock()
            attempts += 1
            let fail = shouldFail
            lock.unlock()
            if fail { throw TestWriteError.boom }
            try LocalJSONFile<[String: NetworkAnnotation]>(url: url, dates: .iso8601, pretty: true)
                .write(snapshot)
        }

        var annotation = NetworkAnnotation()
        annotation.alias = "A"
        store.update(annotation, for: "id")
        XCTAssertThrowsError(try store.flush())
        XCTAssertEqual(store.annotation(for: "id").alias, "A")

        annotation.alias = "B"
        store.update(annotation, for: "id")
        lock.lock()
        shouldFail = false
        lock.unlock()
        try store.flush()

        lock.lock()
        let count = attempts
        lock.unlock()
        XCTAssertEqual(count, 2)
        XCTAssertEqual(AnnotationStore(directory: directory).annotation(for: "id").alias, "B")
    }

    func testFormatterUsesAliasAndTags() {
        let network = makeNetwork(id: "annotated", ssid: "Raw SSID")
        var annotation = NetworkAnnotation()
        annotation.alias = "My Router"
        annotation.tags = ["home"]
        annotation.notes = "Living room"

        let formatter = NetworkColumnFormatter(
            signalDisplayMode: .dbm,
            connectedBSSID: nil,
            metricsByNetworkId: [:],
            annotationsByNetworkId: [network.id: annotation]
        )
        XCTAssertEqual(formatter.text(for: .networkName, network: network), "My Router")
        XCTAssertEqual(formatter.text(for: .apName, network: network), "My Router")
        XCTAssertTrue(formatter.text(for: .annotations, network: network).contains("home"))
        XCTAssertTrue(formatter.text(for: .annotations, network: network).contains("Note"))
    }
}
