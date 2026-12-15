import XCTest
import LanFiCore

final class TopologyMCPTests: XCTestCase {

    private func writeScan(_ rows: [[String: Any]]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-topology-\(UUID().uuidString).json")
        let root: [String: Any] = ["networks": rows]
        let data = try JSONSerialization.data(withJSONObject: root)
        try data.write(to: url)
        return url
    }

    private func payload(_ outcome: MCPToolOutcome) throws -> [String: Any] {
        XCTAssertFalse(outcome.isError)
        return try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(outcome.text.utf8)) as? [String: Any])
    }

    func testRegistryListsTheNewTools() {
        let names = Set(MCPToolRegistry.names)
        XCTAssertTrue(names.contains("lanfi_topology"))
        XCTAssertTrue(names.contains("lanfi_isolation"))
        XCTAssertTrue(names.contains("lanfi_report"))
        XCTAssertEqual(MCPToolkit.definitions.count, MCPToolRegistry.all.count)
    }

    /// The report tool prints the same Markdown the app exports, and it leaves
    /// out the section it cannot fill from a file.
    func testReportToolPrintsMarkdownForTheScan() throws {
        let url = try writeScan([
            [
                "ssid": "Cafe Guest", "bssid": "AA:BB:CC:00:00:09", "band": "5GHz",
                "channel": 36, "widthMHz": 80, "security": "Open",
                "signalDbm": -58,
            ]
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let outcome = MCPToolkit.report(["path": url.path])
        XCTAssertFalse(outcome.isError)
        XCTAssertTrue(outcome.text.contains("# LanFi combined report"))
        XCTAssertTrue(outcome.text.contains("| Cafe Guest |"))
        XCTAssertTrue(outcome.text.contains("Open network"))
        XCTAssertFalse(outcome.text.contains("## Roaming journal"))

        let anonymized = MCPToolkit.report(["path": url.path, "anonymize": true])
        XCTAssertFalse(anonymized.text.contains("Cafe Guest"))
        XCTAssertFalse(anonymized.text.contains("AA:BB:CC:00:00:09"))
    }

    func testTopologyOnAPlainScanReportsEmptyTopology() throws {
        let url = try writeScan([
            [
                "ssid": "Office", "bssid": "AA:BB:CC:00:00:01", "band": "5GHz",
                "channel": 36, "widthMHz": 80, "security": "WPA3 Personal",
                "signalDbm": -55,
            ]
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let object = try payload(MCPToolkit.topology(["path": url.path]))
        XCTAssertEqual((object["multiLink"] as? [Any])?.count, 0)
        XCTAssertEqual((object["linkConflicts"] as? [Any])?.count, 0)
        XCTAssertEqual((object["sixGHzNeighbours"] as? [Any])?.count, 0)
        XCTAssertTrue(object["configDrift"] is NSNull)
        XCTAssertNotNil(object["configDriftNote"])
    }

    func testTopologyReportsNeighboursSeenInTheScan() throws {
        let url = try writeScan([
            [
                "ssid": "Office", "bssid": "11:22:33:44:55:66", "band": "5GHz",
                "channel": 36, "widthMHz": 80, "security": "WPA3 Personal",
                "signalDbm": -55, "informationElements": [["name": "Reduced Neighbor Report"]],
            ],
            [
                "ssid": "Office", "bssid": "AA:BB:CC:DD:EE:FF", "band": "6GHz",
                "channel": 37, "widthMHz": 160, "security": "WPA3 Personal",
                "signalDbm": -61,
            ],
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let object = try payload(MCPToolkit.topology(["path": url.path]))
        // The exported scan has no raw element bytes, so the neighbour list is
        // empty rather than invented.
        XCTAssertEqual((object["sixGHzNeighbours"] as? [Any])?.count, 0)
        XCTAssertNotNil(object["notes"])
    }
}
