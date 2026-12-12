import XCTest

@testable import LanFi

final class MeshEvidenceTests: XCTestCase {
    func testRepeaterSuffixWithTheParentOnAirIsStrongEvidence() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Home"),
            makeNetwork(bssid: "AA:00:00:00:00:02", ssid: "Home_EXT"),
        ]

        let findings = MeshScanner.findings(in: networks)

        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.kind, .repeaterName)
        XCTAssertEqual(findings.first?.confidence, .strong)
        XCTAssertEqual(findings.first?.bssids, ["AA:00:00:00:00:02"])
        XCTAssertTrue(findings.first?.detail.contains("Home") == true)
    }

    func testSuffixWithoutTheParentOnAirIsNotReported() {
        let networks = [makeNetwork(ssid: "Coffee_EXT")]

        XCTAssertTrue(MeshScanner.findings(in: networks).isEmpty)
    }

    func testSuffixMatchingIsCaseInsensitive() {
        XCTAssertEqual(MeshScanner.parentSSID(of: "Net_rpt5g"), "Net")
        XCTAssertEqual(MeshScanner.parentSSID(of: "Net_2GEXT"), "Net")
        XCTAssertNil(MeshScanner.parentSSID(of: "Net"))
    }

    func testHiddenLoadedFiveGHzRadioOfTheSameVendorIsModerate() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Office", band: .band5),
            makeNetwork(
                bssid: "AA:00:00:00:00:02", ssid: "", band: .band5, channel: 149,
                utilization: 78, stations: 0),
        ]

        let findings = MeshScanner.findings(in: networks)

        XCTAssertEqual(findings.map(\.kind), [.hiddenBackhaul])
        XCTAssertEqual(findings.first?.confidence, .moderate)
    }

    func testHiddenRadioOnTwoPointFourGHzIsIgnored() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Office"),
            makeNetwork(
                bssid: "AA:00:00:00:00:02", ssid: "", utilization: 90, stations: 0),
        ]

        XCTAssertTrue(MeshScanner.findings(in: networks).isEmpty)
    }

    func testHiddenRadioFromAnotherVendorIsIgnored() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Office"),
            makeNetwork(
                bssid: "BB:00:00:00:00:02", ssid: "", band: .band5, vendor: "Printer Co",
                utilization: 90, stations: 0),
        ]

        XCTAssertTrue(MeshScanner.findings(in: networks).isEmpty)
    }

    func testBusyRadioNextToAnIdleSiblingOfTheSameSSIDIsReported() {
        let networks = [
            makeNetwork(
                bssid: "AA:00:00:00:00:01", ssid: "Office", band: .band5, channel: 36,
                utilization: 20, stations: 9),
            makeNetwork(
                bssid: "AA:00:00:00:00:02", ssid: "Office", band: .band5, channel: 36,
                utilization: 72, stations: 0),
        ]

        let types = MeshScanner.findings(in: networks).map(\.kind)

        XCTAssertTrue(types.contains(.loadedBackhaul))
    }

    func testASingleRadioIsNeverReportedAsBusyBackhaul() {
        let networks = [
            makeNetwork(ssid: "Office", band: .band5, utilization: 90, stations: 0)
        ]

        XCTAssertFalse(MeshScanner.findings(in: networks).map(\.kind).contains(.loadedBackhaul))
    }

    func testFastTransitionOnOneRadioOnlyIsWeakEvidence() {
        let networks = [
            makeNetwork(
                bssid: "AA:00:00:00:00:01", ssid: "Office", band: .band5, channel: 36,
                fastTransition: true),
            makeNetwork(
                bssid: "AA:00:00:00:00:02", ssid: "Office", band: .band5, channel: 149,
                fastTransition: false),
        ]

        let findings = MeshScanner.findings(in: networks).filter { $0.kind == .transitionAsymmetry }

        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.confidence, .weak)
        XCTAssertEqual(findings.first?.bssids, ["AA:00:00:00:00:02"])
    }

    func testOneBSSIDOnTwoChannelsIsWeakAndNotCalledARepeater() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Office", channel: 6),
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Office", channel: 11),
        ]

        let findings = MeshScanner.findings(in: networks).filter { $0.kind == .sharedMAC }

        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings.first?.confidence, .weak)
        XCTAssertTrue(findings.first?.detail.contains("not by itself") == true)
    }

    func testFindingsAreSortedByConfidence() {
        let networks = [
            makeNetwork(bssid: "AA:00:00:00:00:01", ssid: "Home"),
            makeNetwork(bssid: "AA:00:00:00:00:02", ssid: "Home_EXT"),
            makeNetwork(bssid: "AA:00:00:00:00:03", ssid: "Home", channel: 11),
        ]

        let confidences = MeshScanner.findings(in: networks).map(\.confidence)

        XCTAssertEqual(confidences, confidences.sorted(by: >))
    }
}
