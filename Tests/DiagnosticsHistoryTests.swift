import XCTest

final class DiagnosticsHistoryTests: XCTestCase {
    private struct InjectedFailure: Error {}

    func testStoreRoundTripAndLimit() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagnosticsHistoryStore(directory: directory, limit: 3)
        let reports = (0..<5).map { makeReport(offset: $0) }
        XCTAssertTrue(store.save(reports))
        let loaded = store.load()
        XCTAssertEqual(loaded.count, 3)
        XCTAssertEqual(loaded.last?.id, reports.last?.id)
        XCTAssertTrue(store.clear())
        XCTAssertTrue(store.load().isEmpty)
    }

    func testFailedReportSummaries() {
        let report = makeReport(offset: 0, status: .fail)
        XCTAssertEqual(report.overall, .fail)
        XCTAssertEqual(report.failedCount, 1)
        XCTAssertTrue(report.summary.contains("failed"))
    }

    func testMissingAndEmptyArrayFixturesReadWithoutError() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagnosticsHistoryStore(directory: directory)
        let missing = store.loadResult()
        XCTAssertTrue(missing.reports.isEmpty)
        XCTAssertNil(missing.error)
        XCTAssertEqual(missing.unreadCount, 0)

        let file = directory.appendingPathComponent("diagnostics-history.json")
        try Data("[]".utf8).write(to: file)
        let fresh = DiagnosticsHistoryStore(directory: directory)
        let empty = fresh.loadResult()
        XCTAssertTrue(empty.reports.isEmpty)
        XCTAssertNil(empty.error)
        XCTAssertEqual(empty.unreadCount, 0)
        XCTAssertTrue(fresh.save([makeReport(offset: 1)]))
        XCTAssertEqual(fresh.load().count, 1)
        let raw = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(raw.contains("\"schemaVersion\""))
    }

    func testTruncatedJSONIsInvalidAndIsNotOverwrittenByAutosave() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("diagnostics-history.json")
        let damaged = Data("[{\"id\":\"report-0\"".utf8)
        try damaged.write(to: file)
        let store = DiagnosticsHistoryStore(directory: directory)

        let loaded = store.loadResult()
        XCTAssertTrue(loaded.reports.isEmpty)
        XCTAssertEqual(loaded.unreadCount, 1)
        guard case .invalidJSON = loaded.error else {
            return XCTFail("Expected invalidJSON, got \(String(describing: loaded.error))")
        }
        XCTAssertFalse(store.save([makeReport(offset: 1)]))
        XCTAssertEqual(store.lastError, .unreadableFileNotOverwritten)
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertTrue(store.clear())
        XCTAssertTrue(store.save([makeReport(offset: 1)]))
    }

    func testUnsupportedVersionIsDistinctFromInvalidJSON() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("diagnostics-history.json")
        let raw = Data("{\"schemaVersion\":99,\"payload\":[]}".utf8)
        try raw.write(to: file)
        let store = DiagnosticsHistoryStore(directory: directory)
        let loaded = store.loadResult()
        XCTAssertEqual(loaded.unreadCount, 1)
        XCTAssertEqual(loaded.error, .unsupportedVersion(found: 99, supported: 1))
        XCTAssertFalse(store.save([]))
        XCTAssertEqual(try Data(contentsOf: file), raw)
    }

    func testReadFailureWriteRejectionAndDeleteRejectionReportErrors() throws {
        let directory = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        var readIO = LocalJSONFileIO.live
        readIO.read = { _ in throw InjectedFailure() }
        readIO.exists = { _ in true }
        let readStore = DiagnosticsHistoryStore(directory: directory, io: readIO)
        let loaded = readStore.loadResult()
        XCTAssertEqual(loaded.unreadCount, 1)
        guard case .readFailed = loaded.error else {
            return XCTFail("Expected readFailed, got \(String(describing: loaded.error))")
        }

        var writeIO = LocalJSONFileIO.live
        writeIO.write = { _, _ in throw InjectedFailure() }
        let writeStore = DiagnosticsHistoryStore(directory: directory, io: writeIO)
        XCTAssertFalse(writeStore.save([makeReport(offset: 1)]))
        guard case .writeFailed = writeStore.lastError else {
            return XCTFail("Expected writeFailed, got \(String(describing: writeStore.lastError))")
        }

        try Data("[]".utf8).write(
            to: directory.appendingPathComponent("diagnostics-history.json"))
        var deleteIO = LocalJSONFileIO.live
        deleteIO.remove = { _ in throw InjectedFailure() }
        let deleteStore = DiagnosticsHistoryStore(directory: directory, io: deleteIO)
        XCTAssertFalse(deleteStore.clear())
        guard case .deleteFailed = deleteStore.lastError else {
            return XCTFail("Expected deleteFailed, got \(String(describing: deleteStore.lastError))")
        }
    }

    private func makeTempDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-diag-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeReport(offset: Int, status: DiagnosticStatus = .pass) -> DiagnosticsReport {
        let start = Date().addingTimeInterval(Double(offset))
        let check = DiagnosticCheck(
            id: "check-\(offset)", title: "DNS resolution", category: .dns, status: status,
            value: "1 ms", detail: "ok", durationMilliseconds: 1
        )
        return DiagnosticsReport(
            id: "report-\(offset)", startedAt: start, finishedAt: start.addingTimeInterval(1),
            snapshot: .empty, checks: [check]
        )
    }
}
