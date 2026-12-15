import XCTest
import LanFiCore

final class Iperf3HistoryTests: XCTestCase {

    func testRoundTripMeasurements() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("iperf3-history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = Iperf3HistoryStore(fileURL: url)
        let measurement = Iperf3Measurement(
            host: "192.168.1.10", port: 5201, direction: .download,
            headlineMegabitsPerSecond: 812.5, testedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try store.save([measurement])
        let loaded = try store.load()
        XCTAssertEqual(loaded, [measurement])
    }

    func testMissingFileIsAnEmptyHistory() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("iperf3-history-\(UUID().uuidString).json")
        let store = Iperf3HistoryStore(fileURL: url)
        XCTAssertEqual(try store.load(), [])
    }

    /// A damaged history must reach the caller as an error, not as an empty
    /// list that a later save would overwrite.
    func testMalformedFileThrows() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("iperf3-history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not json".utf8).write(to: url)
        let store = Iperf3HistoryStore(fileURL: url)
        XCTAssertThrowsError(try store.load())
    }
}
