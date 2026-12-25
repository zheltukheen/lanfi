import XCTest

@MainActor
final class HTTPTrafficToolModelTests: XCTestCase {
    private func har(_ entries: [(host: String, url: String, status: Int)]) -> String {
        let items = entries.map { entry in
            """
            {"startedDateTime":"2026-01-01T00:00:00.000Z","request":{"method":"GET","url":"\(entry.url)","headers":[]},"response":{"status":\(entry.status),"statusText":"OK","headers":[],"content":{"size":10,"mimeType":"text/html"}},"time":10,"timings":{"send":1,"wait":8,"receive":1}}
            """
        }
        return
            "{\"log\":{\"version\":\"1.2\",\"creator\":{\"name\":\"Test\",\"version\":\"1\"},\"entries\":[\(items.joined(separator: ","))]}}"
    }

    private func write(_ text: String, name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func tempDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-har-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func testFailedLoadDropsPreviousCaptureAndFilters() async throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let good = try write(
            har([("api.example.com", "https://api.example.com/a", 200)]),
            name: "a.har", in: directory)
        let bad = try write("{}", name: "bad.har", in: directory)
        let model = HTTPTrafficToolModel()
        await model.load(good)?.value
        XCTAssertEqual(model.entries.count, 1)
        model.search = "a"
        model.hostFilter = "api.example.com"
        model.statusFilter = .serverError
        await model.load(bad)?.value
        XCTAssertNil(model.traffic)
        XCTAssertEqual(model.fileName, "")
        XCTAssertTrue(model.entries.isEmpty)
        XCTAssertTrue(model.csv().isEmpty)
        XCTAssertTrue(model.markdownReport().isEmpty)
        XCTAssertFalse(model.isFiltered)
        XCTAssertTrue(model.hosts.isEmpty)
        XCTAssertNotNil(model.errorMessage)
    }

    func testExportsAndInsightsUseTheSameFilteredScope() async throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = try write(
            har([
                ("api.example.com", "https://api.example.com/a", 200),
                ("api.example.com", "https://api.example.com/b", 500),
                ("cdn.example.com", "https://cdn.example.com/c", 200),
            ]), name: "a.har", in: directory)
        let model = HTTPTrafficToolModel()
        await model.load(file)?.value
        XCTAssertEqual(model.insights?.requestCount, 3)
        model.hostFilter = "api.example.com"
        model.statusFilter = .serverError
        XCTAssertTrue(model.isFiltered)
        XCTAssertEqual(model.entries.count, 1)
        XCTAssertEqual(model.insights?.requestCount, 1)
        XCTAssertEqual(model.csv().split(separator: "\n").count, 2)
        let report = model.markdownReport()
        XCTAssertTrue(report.contains("api.example.com"))
        XCTAssertFalse(report.contains("cdn.example.com"))
        XCTAssertEqual(model.hosts.count, 2)
    }

    func testSelectionHiddenByFilterBecomesNil() async throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = try write(
            har([
                ("api.example.com", "https://api.example.com/a", 200),
                ("cdn.example.com", "https://cdn.example.com/c", 200),
            ]), name: "a.har", in: directory)
        let model = HTTPTrafficToolModel()
        await model.load(file)?.value
        XCTAssertEqual(model.selectedEntry?.host, "api.example.com")
        model.hostFilter = "cdn.example.com"
        XCTAssertNil(model.selectedEntry)
    }
}
