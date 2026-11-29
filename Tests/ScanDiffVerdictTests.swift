import LanFiCore
import XCTest

/// G5: a diff is a list; the verdict says which entries somebody meant.
final class ScanDiffVerdictTests: XCTestCase {
    private func network(
        _ bssid: String, ssid: String = "Corp", band: String = "5 GHz", channel: Int = 36,
        width: Int = 80, security: String = "WPA3 Personal", rssi: Int = -55,
        generation: String = "11ax"
    ) -> ScanSnapshotNetwork {
        ScanSnapshotNetwork(
            bssid: bssid, ssid: ssid, band: band, channel: channel, widthMHz: width,
            security: security, rssi: rssi, vendor: "Test Vendor", generation: generation)
    }

    private func snapshot(_ networks: [ScanSnapshotNetwork], label: String = "A") -> ScanSnapshot {
        ScanSnapshot(label: label, networks: networks)
    }

    private func verdict(
        _ before: [ScanSnapshotNetwork], _ after: [ScanSnapshotNetwork]
    ) -> ScanDiffVerdict {
        ScanSnapshotDiff.compare(before: snapshot(before), after: snapshot(after, label: "B"))
            .verdict()
    }

    func testSecurityDowngradeIsUnexpected() {
        let result = verdict(
            [network("AA:00:00:00:00:01")], [network("AA:00:00:00:00:01", security: "Open")])
        XCTAssertEqual(result.findings.count, 1)
        XCTAssertEqual(result.findings.first?.kind, .securityWeakened)
        XCTAssertEqual(result.findings.first?.severity, .unexpected)
        XCTAssertEqual(result.unexpectedCount, 1)
    }

    func testSecurityUpgradeIsExpected() {
        let result = verdict(
            [network("AA:00:00:00:00:01", security: "Open")],
            [network("AA:00:00:00:00:01", security: "WPA2 Personal")])
        XCTAssertEqual(result.findings.first?.kind, .securityStrengthened)
        XCTAssertEqual(result.findings.first?.severity, .expected)
    }

    func testSameStrengthRenameNeedsACheck() {
        let result = verdict(
            [network("AA:00:00:00:00:01", security: "WPA3 Personal")],
            [network("AA:00:00:00:00:01", security: "WPA3 Enterprise")])
        XCTAssertEqual(result.findings.first?.kind, .securityChanged)
        XCTAssertEqual(result.findings.first?.severity, .attention)
    }

    func testUnknownSecurityCountsAsOpen() {
        XCTAssertEqual(ScanSnapshotDiff.securityRank("Open"), 0)
        XCTAssertEqual(ScanSnapshotDiff.securityRank("WEP"), 1)
        XCTAssertEqual(ScanSnapshotDiff.securityRank("WPA Personal"), 2)
        XCTAssertEqual(ScanSnapshotDiff.securityRank("WPA2/WPA3 Personal"), 4)
        XCTAssertEqual(ScanSnapshotDiff.securityRank("mystery"), 0)
    }

    func testChannelPlanChangeIsExpectedAndANarrowerChannelIsNot() {
        let moved = verdict(
            [network("AA:00:00:00:00:01", channel: 36)],
            [network("AA:00:00:00:00:01", channel: 44)])
        XCTAssertEqual(moved.findings.first?.kind, .channelChanged)
        XCTAssertEqual(moved.findings.first?.severity, .expected)

        let narrowed = verdict(
            [network("AA:00:00:00:00:01", width: 160)],
            [network("AA:00:00:00:00:01", width: 80)])
        XCTAssertEqual(narrowed.findings.first?.kind, .bandwidthNarrowed)
        XCTAssertEqual(narrowed.findings.first?.severity, .attention)

        let widened = verdict(
            [network("AA:00:00:00:00:01", width: 80)],
            [network("AA:00:00:00:00:01", width: 160)])
        XCTAssertEqual(widened.findings.first?.kind, .bandwidthWidened)
        XCTAssertEqual(widened.findings.first?.severity, .expected)
    }

    func testSignalDropIsUnexpectedAndASmallDriftIsNotReported() {
        let dropped = verdict(
            [network("AA:00:00:00:00:01", rssi: -55)],
            [network("AA:00:00:00:00:01", rssi: -70)])
        XCTAssertEqual(dropped.findings.first?.kind, .signalDropped)
        XCTAssertEqual(dropped.findings.first?.severity, .unexpected)
        XCTAssertEqual(dropped.findings.first?.from, "-55 dBm")

        let drift = verdict(
            [network("AA:00:00:00:00:01", rssi: -55)],
            [network("AA:00:00:00:00:01", rssi: -62)])
        XCTAssertTrue(drift.isEmpty)
    }

    func testNewRadioIsAWatchItemAndALostAPIsUnexpected() {
        let appeared = verdict(
            [network("AA:00:00:00:00:01")],
            [network("AA:00:00:00:00:01"), network("AA:00:00:00:00:02")])
        XCTAssertEqual(appeared.findings.first?.kind, .appeared)
        XCTAssertEqual(appeared.findings.first?.severity, .attention)

        let disappeared = verdict(
            [network("AA:00:00:00:00:01"), network("AA:00:00:00:00:02")],
            [network("AA:00:00:00:00:01")])
        XCTAssertEqual(disappeared.findings.first?.kind, .disappeared)
        XCTAssertEqual(disappeared.findings.first?.severity, .unexpected)
    }

    func testUnexpectedFindingsComeFirst() {
        let result = verdict(
            [network("AA:00:00:00:00:01", channel: 36, rssi: -50)],
            [
                network("AA:00:00:00:00:01", channel: 44, rssi: -70),
                network("AA:00:00:00:00:02"),
            ])
        XCTAssertEqual(result.findings.map(\.severity), [.unexpected, .attention, .expected])
        XCTAssertEqual(
            Set(result.findings.compactMap { $0.severity == .unexpected ? $0.kind : nil }),
            Set<ScanDiffVerdict.Kind>([.signalDropped]))
    }

    func testIdenticalScansHaveNoVerdict() {
        let result = verdict(
            [network("AA:00:00:00:00:01")], [network("AA:00:00:00:00:01")])
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(result.unexpectedCount, 0)
    }
}
