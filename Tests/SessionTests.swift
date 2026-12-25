import XCTest

final class SessionTests: XCTestCase {
    func testSessionRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SessionStore(directory: directory)
        let network = makeNetwork(id: "session-network", ssid: "Session Wi-Fi", band: .band5, channel: 36)
        var annotation = NetworkAnnotation()
        annotation.alias = "Saved AP"

        let saved = try store.save(name: "Office", networks: [network], annotations: [network.id: annotation])
        XCTAssertEqual(saved.name, "Office")
        XCTAssertEqual(saved.networkCount, 1)

        let sessions = store.sessions()
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.networks.first?.ssid, "Session Wi-Fi")
        XCTAssertEqual(sessions.first?.annotations[network.id]?.alias, "Saved AP")

        XCTAssertTrue(try store.delete(saved))
        XCTAssertTrue(store.sessions().isEmpty)
    }

    func testSessionUpdatePreservesIdentityAndSurvivesReload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SessionStore(directory: directory)
        let network = makeNetwork(id: "session-network", ssid: "Session Wi-Fi", band: .band5, channel: 36)
        let saved = try store.save(name: "Office", networks: [network], annotations: [:])
        var annotation = NetworkAnnotation()
        annotation.alias = "Edited"
        let updated = try store.update(saved, annotations: [network.id: annotation])

        XCTAssertEqual(updated.id, saved.id)
        XCTAssertEqual(updated.createdAt, saved.createdAt)
        XCTAssertEqual(updated.name, saved.name)
        XCTAssertEqual(updated.networks, saved.networks)

        let reloaded = SessionStore(directory: directory).sessions()
        XCTAssertEqual(reloaded.count, 1)
        XCTAssertEqual(reloaded.first?.annotations[network.id]?.alias, "Edited")
    }

    func testListKeepsValidSessionsAndCountsUnreadFiles() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SessionStore(directory: directory)
        let network = makeNetwork(id: "valid", ssid: "Valid", band: .band5, channel: 36)
        _ = try store.save(name: "Valid", networks: [network], annotations: [:])
        try Data("{".utf8).write(to: directory.appendingPathComponent("broken.json"))
        try Data("{\"schemaVersion\":99,\"payload\":{}}".utf8).write(
            to: directory.appendingPathComponent("future.json"))

        let listed = store.list()
        XCTAssertEqual(listed.sessions.map(\.name), ["Valid"])
        XCTAssertEqual(listed.unreadCount, 2)
        XCTAssertNotNil(listed.error)
        XCTAssertEqual(store.sessions().map(\.name), ["Valid"])
    }

    func testLegacyPlainSessionFileStillDecodes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let legacy = ScanSession(
            id: UUID(), name: "Legacy", createdAt: Date(timeIntervalSince1970: 100),
            networks: [], annotations: [:])
        let plain = try JSONEncoder().encode(legacy)
        try plain.write(to: directory.appendingPathComponent("\(legacy.id.uuidString).json"))
        let listed = SessionStore(directory: directory).list()
        XCTAssertEqual(listed.sessions.map(\.name), ["Legacy"])
        XCTAssertEqual(listed.unreadCount, 0)
        XCTAssertNil(listed.error)
    }

    func testDeleteAndWriteFailureDoNotReportFalseSuccess() throws {
        struct InjectedFailure: Error {}
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let liveStore = SessionStore(directory: directory)
        let saved = try liveStore.save(name: "Keep", networks: [], annotations: [:])

        var deleteIO = LocalJSONFileIO.live
        deleteIO.remove = { _ in throw InjectedFailure() }
        let deleteStore = SessionStore(directory: directory, io: deleteIO)
        XCTAssertThrowsError(try deleteStore.delete(saved))
        XCTAssertEqual(deleteStore.list().sessions.map(\.name), ["Keep"])

        var writeIO = LocalJSONFileIO.live
        writeIO.write = { _, _ in throw InjectedFailure() }
        let writeStore = SessionStore(directory: directory, io: writeIO)
        XCTAssertThrowsError(try writeStore.save(name: "Lost", networks: [], annotations: [:]))
        XCTAssertEqual(liveStore.list().sessions.map(\.name), ["Keep"])
    }

    func testSessionsAreSortedNewestFirst() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SessionStore(directory: directory)
        _ = try store.save(name: "First", networks: [], annotations: [:])
        Thread.sleep(forTimeInterval: 0.01)
        _ = try store.save(name: "Second", networks: [], annotations: [:])
        XCTAssertEqual(store.sessions().first?.name, "Second")
    }
}
