import XCTest

final class SSIDConsistencyAuditTests: XCTestCase {
    private func network(
        _ bssid: String, ssid: String = "Home", channel: Int = 36,
        band: WiFiBand = .band5, security: String = "WPA2"
    ) -> NetworkModel {
        NetworkModel(
            summaryID: bssid, bssid: bssid, ssid: ssid, band: band, channel: channel,
            security: security, signal: -55)
    }

    func testSecondBSSIDForOneSSIDIsInformationalNotAnAttack() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("AA:BB:CC:DD:EE:01"),
            network("AA:BB:CC:DD:EE:02", channel: 6, band: .band24),
        ])
        let ess = try XCTUnwrap(report.findings.first { $0.kind == .essGroup })
        XCTAssertTrue(ess.text.contains("normal for multi-AP"))
        XCTAssertFalse(report.findings.contains { $0.kind == .malformedBSSID })
        XCTAssertFalse(ess.text.lowercased().contains("evil"))
    }

    func testSameBSSIDOnTwoChannelsIsInconsistencyToVerify() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("AA:BB:CC:DD:EE:01", channel: 36),
            network("AA:BB:CC:DD:EE:01", channel: 6, band: .band24),
        ])
        let finding = try XCTUnwrap(report.findings.first { $0.kind == .channelInconsistency })
        XCTAssertTrue(finding.text.contains("inconsistency to verify"))
        XCTAssertTrue(finding.text.contains("6, 36"))
        XCTAssertFalse(finding.text.lowercased().contains("evil twin"))
    }

    func testSameBSSIDWithDifferentSecurityIsFlagged() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("AA:BB:CC:DD:EE:01", security: "WPA2"),
            network("AA:BB:CC:DD:EE:01", security: "WPA3"),
        ])
        XCTAssertTrue(report.findings.contains { $0.kind == .securityInconsistency })
        XCTAssertTrue(report.findings.contains { $0.kind == .securityVaries })
    }

    func testLocallyAdministeredBSSIDsAreAggregatedAsInfo() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("02:11:22:33:44:01", ssid: "Guest"),
            network("06:11:22:33:44:02", ssid: "Guest"),
        ])
        let finding = try XCTUnwrap(report.findings.first { $0.kind == .locallyAdministered })
        XCTAssertTrue(finding.text.contains("2 BSSIDs"))
        XCTAssertTrue(finding.text.contains("informational"))
    }

    func testMalformedBSSIDsAreListed() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("01:00:5E:00:00:01", ssid: "A"),
            network("00:00:00:00:00:00", ssid: "B"),
            network("not-a-bssid", ssid: "C"),
        ])
        let malformed = report.findings.filter { $0.kind == .malformedBSSID }
        XCTAssertEqual(malformed.count, 3)
        XCTAssertTrue(malformed.allSatisfy { $0.text.contains("malformed address") })
    }

    func testHiddenSSIDsAreNotGroupedTogether() {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [
            network("A4:BB:CC:DD:EE:01", ssid: ""),
            network("A4:BB:CC:DD:EE:02", ssid: ""),
        ])
        XCTAssertFalse(report.findings.contains { $0.kind == .essGroup })
        XCTAssertTrue(report.findings.contains { $0.kind == .none })
        XCTAssertEqual(report.ssidCount, 0)
    }

    func testEmptyScanIsNotACleanNetworkVerdict() throws {
        let report = SSIDConsistencyAuditAnalyzer.report(networks: [])
        let finding = try XCTUnwrap(report.findings.first { $0.kind == .none })
        XCTAssertTrue(finding.text.contains("not a clean-network verdict"))
    }
}
