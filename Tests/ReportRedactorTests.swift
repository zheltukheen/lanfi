import XCTest
@testable import LanFi

final class ReportRedactorTests: XCTestCase {
    func testReplacesIPsMACsHostsAndKeepsCorrelation() {
        let input = """
            route: 192.168.1.1 via 192.168.1.1 on en0
            other: 192.168.1.2
            mac: AA:BB:CC:DD:EE:01 and aa:bb:cc:dd:ee:01
            host: Johns-MacBook-Pro.local
            """
        let output = ReportRedactor.redact(input)
        XCTAssertFalse(output.contains("192.168.1.1"))
        XCTAssertFalse(output.contains("192.168.1.2"))
        XCTAssertFalse(output.contains("AA:BB:CC:DD:EE:01"))
        XCTAssertFalse(output.contains("Johns-MacBook-Pro.local"))
        let firstCount = output.components(separatedBy: "ip-1").count - 1
        XCTAssertEqual(firstCount, 2)
        let macCount = output.components(separatedBy: "mac-1").count - 1
        XCTAssertEqual(macCount, 2)
        XCTAssertTrue(output.contains("host-1"))
    }

    func testIPv6WithZoneIsAliased() {
        let output = ReportRedactor.redact("fe80::1%en0 and fe80::1%utun3")
        XCTAssertFalse(output.contains("fe80::1"))
        XCTAssertFalse(output.contains("en0"))
        XCTAssertTrue(output.contains("ip-1"))
        XCTAssertEqual(output.components(separatedBy: "ip-1").count - 1, 2)
    }

    func testMarkdownHasTitleAndRedactsAuth() {
        let markdown = ReportRedactor.markdown(
            from: "password=hunter2 server 10.0.0.5", title: "Report")
        XCTAssertTrue(markdown.hasPrefix("# Report\n\n"))
        XCTAssertFalse(markdown.contains("hunter2"))
        XCTAssertFalse(markdown.contains("10.0.0.5"))
    }

    func testPACUserinfoQueryAndHeadersAreRedacted() {
        let input = """
            PAC: http://alice:hunter2@proxy.corp.example:8080/proxy.pac?token=abc123&sig=deadbeef
            Authorization: Bearer supersecrettoken
            X-API-Key: 3f9a8b7c6d5e4f3a
            """
        let output = ReportRedactor.redact(input)
        for secret in ["alice", "hunter2", "abc123", "deadbeef", "supersecrettoken", "3f9a8b7c6d5e4f3a"] {
            XCTAssertFalse(output.contains(secret), "\(secret) leaked in \(output)")
        }
        XCTAssertTrue(output.contains("user-1@"))
        XCTAssertTrue(output.contains("token=secret-"))
    }

    func testSSIDAndUpnpFriendlyNameAreRedacted() {
        let input = "SSID: Johns iPhone 15\n<friendlyName>Johns-MacBook-Pro</friendlyName>"
        let output = ReportRedactor.redact(input)
        XCTAssertFalse(output.contains("Johns iPhone 15"))
        XCTAssertFalse(output.contains("Johns-MacBook-Pro"))
        XCTAssertTrue(output.contains("SSID: ssid-1"))
        XCTAssertTrue(output.contains("<friendlyName>upnp-1</friendlyName>"))
        XCTAssertEqual(output, ReportRedactor.redact(output))
    }

    func testIsDeterministicAndIdempotent() {
        let text = "10.0.0.1 10.0.0.2 aa:bb:cc:dd:ee:ff"
        let first = ReportRedactor.redact(text)
        XCTAssertEqual(first, ReportRedactor.redact(text))
        XCTAssertEqual(first, ReportRedactor.redact(first))
    }

    func testFileWriterWritesAndReplaces() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-report-\(UUID().uuidString).md")
        defer { try? FileManager.default.removeItem(at: url) }
        try ReportFileWriter.write("first", to: url)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "first")
        try ReportFileWriter.write("second", to: url)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "second")
    }
}
