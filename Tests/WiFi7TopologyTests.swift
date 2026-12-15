import XCTest
import LanFiCore

final class APMLDGraphTests: XCTestCase {
    private func multiLinkElement(apMLD: String, details: [String]) -> InformationElement {
        InformationElement(
            id: "ml-\(apMLD)-\(details.count)", elementId: 255, length: 10,
            name: "Extension: Multi-Link", summary: "Multi-Link · Basic",
            detailLines: ["AP MLD address: \(apMLD)"] + details,
            rawHex: ""
        )
    }

    func testJoinsAdvertisedLinksWithScannedRows() {
        let mld = "AA:AA:AA:AA:AA:00"
        let low = makeNetwork(
            bssid: "AA:AA:AA:AA:AA:01", ssid: "Home", band: .band24, channel: 6, signal: -50,
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 1 BSSID: AA:AA:AA:AA:AA:02"])
            ])
        let high = makeNetwork(
            bssid: "AA:AA:AA:AA:AA:02", ssid: "Home", band: .band5, channel: 36, signal: -62,
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 0 BSSID: AA:AA:AA:AA:AA:01"])
            ])

        let report = APMLDGraph.report(networks: [low, high])
        XCTAssertEqual(report.groups.count, 1)
        let group = report.groups[0]
        XCTAssertEqual(group.apMLD, mld)
        XCTAssertEqual(group.ssid, "Home")
        XCTAssertEqual(group.links.count, 2)
        XCTAssertEqual(group.visibleCount, 2)
        XCTAssertEqual(group.links.first { $0.linkID == 0 }?.channel, 6)
        XCTAssertEqual(group.links.first { $0.linkID == 1 }?.channel, 36)
        XCTAssertTrue(report.conflicts.isEmpty)
    }

    func testAdvertisedLinkMissingFromScanIsMarkedNotSeen() {
        let mld = "BB:BB:BB:BB:BB:00"
        let only = makeNetwork(
            bssid: "BB:BB:BB:BB:BB:01", ssid: "Office", channel: 6,
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 2 BSSID: BB:BB:BB:BB:BB:03"])
            ])
        let report = APMLDGraph.report(networks: [only])
        let group = report.groups.first
        XCTAssertEqual(group?.links.count, 2)
        let missing = group?.links.first { $0.bssid == "BB:BB:BB:BB:BB:03" }
        XCTAssertEqual(missing?.seenNow, false)
        XCTAssertNil(missing?.channel)
        // The reporting AP is a link with an unknown ID.
        let reporter = group?.links.first { $0.bssid == "BB:BB:BB:BB:BB:01" }
        XCTAssertEqual(reporter?.seenNow, true)
        XCTAssertNil(reporter?.linkID)
    }

    func testOneLinkIDWithTwoBSSIDsIsAConflict() {
        let mld = "CC:CC:CC:CC:CC:00"
        let first = makeNetwork(
            bssid: "CC:CC:CC:CC:CC:01", ssid: "Lab",
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 1 BSSID: CC:CC:CC:CC:CC:02"])
            ])
        let second = makeNetwork(
            bssid: "CC:CC:CC:CC:CC:04", ssid: "Lab",
            informationElements: [
                multiLinkElement(apMLD: mld, details: ["Link 1 BSSID: CC:CC:CC:CC:CC:03"])
            ])
        let report = APMLDGraph.report(networks: [first, second])
        XCTAssertEqual(report.conflicts.count, 1)
        XCTAssertEqual(report.conflicts.first?.linkID, 1)
        XCTAssertEqual(report.conflicts.first?.bssids.count, 2)
    }

    func testNetworkWithoutMultiLinkElementIsIgnored() {
        XCTAssertTrue(APMLDGraph.report(networks: [makeNetwork()]).isEmpty)
    }
}

final class RNRMapTests: XCTestCase {
    private func rnrElement() -> InformationElement {
        // Type 0, count 1, length 13; class 133, channel 37; offset 0, BSSID,
        // short SSID, BSS parameters, 20 MHz PSD -1.
        let hex = "00 0D 85 25 00 AA BB CC DD EE FF 04 03 02 01 10 FF"
        return InformationElement(
            id: "201-1", elementId: 201, length: 17, name: "Reduced Neighbor Report",
            summary: "1 neighbour · 1 on 6 GHz", detailLines: [], rawHex: hex)
    }

    func testNeighbourIsJoinedWithTheScannedBSSID() {
        let reporter = makeNetwork(
            bssid: "11:22:33:44:55:66", ssid: "Home", band: .band5, channel: 36,
            informationElements: [rnrElement()])
        let neighbour = makeNetwork(
            bssid: "AA:BB:CC:DD:EE:FF", ssid: "Home", band: .band6, channel: 37,
            signal: -58)

        let entries = RNRMap.sixGHzEntries(in: [reporter, neighbour])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.neighbor.channel, 37)
        XCTAssertEqual(entries.first?.visibleBSSID, "AA:BB:CC:DD:EE:FF")
        XCTAssertEqual(entries.first?.visibleSignal, -58)
        XCTAssertEqual(entries.first?.reportingSSID, "Home")
    }

    func testNeighbourNotInScanStaysUnmeasured() {
        let reporter = makeNetwork(
            bssid: "11:22:33:44:55:66", ssid: "Home", informationElements: [rnrElement()])
        let entries = RNRMap.entries(in: [reporter])
        XCTAssertEqual(entries.count, 1)
        XCTAssertFalse(entries.first?.isVisible ?? true)
        XCTAssertNil(entries.first?.visibleSignal)
    }

    func testNonSixGHzNeighbourIsDroppedFromTheSixGHzMap() {
        // Operating class 121 is 5 GHz, so this neighbour is not a 6 GHz hint.
        let bytes = "00 0D 79 24 00 AA BB CC DD EE FF 04 03 02 01 10 FF"
        let element = InformationElement(
            id: "201-2", elementId: 201, length: 17, name: "Reduced Neighbor Report",
            summary: "", detailLines: [], rawHex: bytes)
        let reporter = makeNetwork(informationElements: [element])
        XCTAssertTrue(RNRMap.entries(in: [reporter]).count == 1)
        XCTAssertTrue(RNRMap.sixGHzEntries(in: [reporter]).isEmpty)
    }
}

final class ConfigDriftReportTests: XCTestCase {
    private func snapshot(_ networks: [NetworkModel]) -> ScanSnapshot {
        ScanSnapshotBuilder.snapshot(label: "Before", networks: networks)
    }

    func testSecurityAndWidthChangesAreRegressions() {
        let before = makeNetwork(
            bssid: "AA:BB:CC:00:00:01", ssid: "Office", band: .band5, channel: 36, width: 80,
            security: "WPA3 Personal", signal: -55)
        let after = makeNetwork(
            bssid: "AA:BB:CC:00:00:01", ssid: "Office", band: .band5, channel: 36, width: 40,
            security: "WPA2 Personal", signal: -70)

        let report = ConfigDriftReport.build(baseline: snapshot([before]), current: [after])
        XCTAssertEqual(report.changes.count, 2)
        XCTAssertEqual(report.regressionCount, 2)
        XCTAssertFalse(report.changes.contains { $0.field == .channel })
    }

    func testSignalAloneIsNotDrift() {
        let before = makeNetwork(bssid: "AA:BB:CC:00:00:02", signal: -50)
        let after = makeNetwork(bssid: "AA:BB:CC:00:00:02", signal: -85)
        let report = ConfigDriftReport.build(baseline: snapshot([before]), current: [after])
        XCTAssertTrue(report.isClean)
        XCTAssertEqual(report.appearedCount, 0)
        XCTAssertEqual(report.disappearedCount, 0)
    }

    func testChannelMoveIsNotARegression() {
        let before = makeNetwork(bssid: "AA:BB:CC:00:00:03", band: .band5, channel: 36)
        let after = makeNetwork(bssid: "AA:BB:CC:00:00:03", band: .band5, channel: 44)
        let report = ConfigDriftReport.build(baseline: snapshot([before]), current: [after])
        XCTAssertEqual(report.changes.count, 1)
        XCTAssertEqual(report.changes.first?.field, .channel)
        XCTAssertFalse(report.changes.first?.isRegression ?? true)
    }

    func testNewAndLostBSSIDsAreCounted() {
        let kept = makeNetwork(bssid: "AA:BB:CC:00:00:04")
        let lost = makeNetwork(bssid: "AA:BB:CC:00:00:05")
        let added = makeNetwork(bssid: "AA:BB:CC:00:00:06")
        let report = ConfigDriftReport.build(
            baseline: snapshot([kept, lost]), current: [kept, added])
        XCTAssertEqual(report.appearedCount, 1)
        XCTAssertEqual(report.disappearedCount, 1)
        XCTAssertEqual(report.baselineLabel, "Before")
    }

    /// The Shortcut dialog says what changed, kept short and countable.
    func testShortcutSummaryCountsWhatChanged() {
        let unchanged = makeNetwork(bssid: "AA:BB:CC:00:00:07")
        let clean = ConfigDriftReport.build(baseline: snapshot([unchanged]), current: [unchanged])
        XCTAssertEqual(clean.shortcutSummary, "No configuration changes since Before.")

        let before = makeNetwork(
            bssid: "AA:BB:CC:00:00:08", band: .band5, channel: 36, width: 80,
            security: "WPA3 Personal")
        let after = makeNetwork(
            bssid: "AA:BB:CC:00:00:08", band: .band5, channel: 36, width: 40,
            security: "WPA2 Personal")
        let added = makeNetwork(bssid: "AA:BB:CC:00:00:09")
        let report = ConfigDriftReport.build(baseline: snapshot([before]), current: [after, added])
        XCTAssertEqual(
            report.shortcutSummary,
            "Since Before: 2 changes, 2 regressions, 1 access point appeared.")
    }

    /// A chosen baseline wins over the newest one, and a choice that points at
    /// a deleted save falls back instead of reporting nothing.
    func testChosenBaselineWinsAndAStaleChoiceFallsBack() {
        let older = ScanSnapshot(label: "Before", createdAt: Date(timeIntervalSince1970: 10), networks: [])
        let newer = ScanSnapshot(label: "After", createdAt: Date(timeIntervalSince1970: 20), networks: [])
        let snapshots = [older, newer]

        XCTAssertEqual(
            ConfigDriftReport.baseline(in: snapshots, id: older.id.uuidString)?.label, "Before")
        XCTAssertEqual(ConfigDriftReport.baseline(in: snapshots, id: "")?.label, "After")
        XCTAssertEqual(ConfigDriftReport.baseline(in: snapshots, id: nil)?.label, "After")
        XCTAssertEqual(
            ConfigDriftReport.baseline(in: snapshots, id: UUID().uuidString)?.label, "After")
        XCTAssertNil(ConfigDriftReport.baseline(in: [], id: nil))
    }
}
