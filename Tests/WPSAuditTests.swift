import XCTest
import LanFiCore
@testable import LanFi

final class WPSAuditTests: XCTestCase {
    private func network(ssid: String, lines: [String]) -> NetworkModel {
        let element = InformationElement(
            id: "221-1", elementId: 221, length: 32, name: "WPS",
            summary: lines.first ?? "Wi-Fi Protected Setup (WPS)",
            detailLines: lines, rawHex: "-")
        return NetworkModel(
            summaryID: "wps-\(ssid)", bssid: "aa:bb:cc:dd:ee:ff", ssid: ssid,
            band: .band5, channel: 36, security: "WPA2", signal: -50,
            wps: lines.first, wpsEnabled: true, informationElements: [element])
    }

    func testNoWPSIsInformationalNotProof() {
        let plain = NetworkModel(
            summaryID: "plain", bssid: "aa:bb:cc:dd:ee:01", ssid: "Plain",
            band: .band5, channel: 44, security: "WPA3", signal: -55)
        let report = WPSAuditAnalyzer.report(networks: [plain])
        XCTAssertEqual(report.advertisedCount, 0)
        XCTAssertEqual(report.findings.map(\.kind), [.none])
        XCTAssertFalse(report.findings[0].text.contains("disabled"))
    }

    func testPinMethodsAndLockedWording() {
        let net = network(
            ssid: "Home",
            lines: [
                "Wi-Fi Protected Setup (WPS); Configured; Setup locked; AP",
                "WPS State: Configured",
                "AP Setup Locked: yes",
                "Methods: PushButton, Keypad",
            ])
        let report = WPSAuditAnalyzer.report(networks: [net])
        XCTAssertEqual(report.advertisedCount, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .pinMethods })
        let locked = report.findings.first { $0.kind == .setupLocked }
        XCTAssertNotNil(locked)
        XCTAssertTrue(locked?.text.contains("mitigation") == true)
        XCTAssertFalse(report.findings.contains { $0.text.contains("disabled") })
    }

    func testNotConfiguredRegistrarAndMalformed() {
        let net = network(
            ssid: "Cafe",
            lines: [
                "Wi-Fi Protected Setup (WPS); Not configured",
                "WPS State: Not configured",
                "AP Setup Locked: no",
                "Selected Registrar: yes",
                "Methods: Keypad",
            ])
        let report = WPSAuditAnalyzer.report(networks: [net])
        XCTAssertTrue(report.findings.contains { $0.kind == .stateNotConfigured })
        XCTAssertTrue(report.findings.contains { $0.kind == .lockNotReported })
        XCTAssertTrue(report.findings.contains { $0.kind == .registrarActive })

        let bad = network(
            ssid: "Bad",
            lines: ["Wi-Fi Protected Setup (WPS); malformed attributes", "WPS attributes are truncated or malformed"])
        let badReport = WPSAuditAnalyzer.report(networks: [bad])
        XCTAssertTrue(badReport.findings.contains { $0.kind == .malformed })
        XCTAssertFalse(badReport.findings.contains { $0.kind == .pinMethods })
    }
}
