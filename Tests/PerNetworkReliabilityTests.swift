import LanFiCore
import XCTest

final class PerNetworkReliabilityTests: XCTestCase {
    /// A Monday so "separate days" does not depend on the run date.
    private let day1 = Date(timeIntervalSince1970: 1_780_070_400)

    private func network(ssid: String, bssid: String, signal: Int, at: Date) -> NetworkModel {
        NetworkModel(
            summaryID: bssid, bssid: bssid, ssid: ssid, band: .band5, channel: 36,
            generation: .mode11ax, security: "WPA2", signal: signal)
    }

    private func sample(_ network: NetworkModel, at: Date) -> MonitorSample {
        MonitorSample(network: network, at: at)
    }

    private func event(_ kind: MonitorEventKind, ssid: String, bssid: String, at: Date)
        -> MonitorEvent
    {
        MonitorEvent(at: at, kind: kind, bssid: bssid, ssid: ssid, detail: "")
    }

    /// Home on day 1: half a minute apart, weak, with a ten-minute silence in
    /// the middle. Cafe on day 1: the same minutes, strong, no silence.
    private func fixture() -> MonitorSnapshot {
        var snapshot = MonitorSnapshot()
        let home = network(ssid: "Home", bssid: "AA:AA:AA:AA:AA:AA", signal: -78, at: day1)
        let cafe = network(ssid: "Cafe", bssid: "BB:BB:BB:BB:BB:BB", signal: -50, at: day1)
        for minute in 0..<30 {
            let at = day1.addingTimeInterval(Double(minute) * 60)
            snapshot.samples.append(sample(cafe, at: at))
            if !(10..<20).contains(minute) {
                snapshot.samples.append(sample(home, at: at))
            }
        }
        // Two Home disconnects on separate days; one Cafe disconnect repeated
        // on the same day.
        snapshot.events = [
            event(.disconnected, ssid: "Home", bssid: home.bssid, at: day1.addingTimeInterval(600)),
            event(
                .disconnected, ssid: "Home", bssid: home.bssid,
                at: day1.addingTimeInterval(24 * 3_600 + 600)),
            event(.disconnected, ssid: "Cafe", bssid: cafe.bssid, at: day1.addingTimeInterval(900)),
            event(.disconnected, ssid: "Cafe", bssid: cafe.bssid, at: day1.addingTimeInterval(1_500)),
        ]
        return snapshot
    }

    func testScopesGroupBSSIDsUnderTheirSSID() {
        let scopes = ReliabilityScopeAssessor.scopes(in: fixture())
        XCTAssertEqual(scopes.map(\.ssid), ["Cafe", "Home"])
        XCTAssertEqual(scopes.first?.sampleCount, 30)
        XCTAssertEqual(scopes.last?.bssids, ["AA:AA:AA:AA:AA:AA"])
    }

    func testAnotherNetworksSamplesDoNotMoveTheScore() {
        let snapshot = fixture()
        let all = ReliabilityScopeAssessor.assess(.allNetworks, snapshot: snapshot)
        let home = ReliabilityScopeAssessor.assess(.network(ssid: "Home"), snapshot: snapshot)

        XCTAssertEqual(all.assessment.sampleCount, 50)
        XCTAssertEqual(home.assessment.sampleCount, 20)
        // Home is weak throughout and the all-networks average is dragged up
        // by Cafe; the two assessments are not the same number.
        XCTAssertEqual(home.assessment.averageRSSI, -78)
        XCTAssertEqual(all.assessment.averageRSSI, -61)
        XCTAssertNotEqual(all.assessment.score, home.assessment.score)

        // Dropping Cafe entirely leaves Home's assessment untouched.
        var homeOnly = snapshot
        homeOnly.samples = snapshot.samples.filter { $0.ssid == "Home" }
        homeOnly.events = snapshot.events.filter { $0.ssid == "Home" }
        let isolated = ReliabilityScopeAssessor.assess(.network(ssid: "Home"), snapshot: homeOnly)
        XCTAssertEqual(isolated.assessment.score, home.assessment.score)
        XCTAssertEqual(isolated.assessment.coverage, home.assessment.coverage)
    }

    func testCoverageAndGapsAreReportedPerNetwork() {
        let snapshot = fixture()
        let home = ReliabilityScopeAssessor.assess(.network(ssid: "Home"), snapshot: snapshot)
        let cafe = ReliabilityScopeAssessor.assess(.network(ssid: "Cafe"), snapshot: snapshot)

        XCTAssertEqual(home.assessment.gaps.count, 1)
        XCTAssertEqual(cafe.assessment.gaps.count, 0)
        XCTAssertLessThan(home.assessment.coverage, 1)
        XCTAssertEqual(cafe.assessment.coverage, 1)
        XCTAssertGreaterThan(home.assessment.unobservedSeconds, 0)
        XCTAssertEqual(cafe.assessment.unobservedSeconds, 0)
    }

    func testATwoDayProblemIsRecurringAndASameDayRepeatIsNot() {
        let snapshot = fixture()
        let home = ReliabilityScopeAssessor.assess(.network(ssid: "Home"), snapshot: snapshot)
        let cafe = ReliabilityScopeAssessor.assess(.network(ssid: "Cafe"), snapshot: snapshot)

        XCTAssertTrue(home.recurring.contains(.disconnected))
        XCTAssertEqual(home.days(for: .disconnected), 2)
        XCTAssertFalse(cafe.recurring.contains(.disconnected))
        XCTAssertEqual(cafe.days(for: .disconnected), 1)
    }

    func testAllNetworksKeepsTheBothNetworkEvents() {
        let all = ReliabilityScopeAssessor.assess(.allNetworks, snapshot: fixture())
        let disconnects = all.assessment.problems.first { $0.signal == .disconnected }
        XCTAssertEqual(disconnects?.count, 4)
        XCTAssertTrue(all.recurring.contains(.disconnected))
    }

    func testAnEmptyHistoryHasNoScopeAndAnInsufficientAssessment() {
        let snapshot = MonitorSnapshot()
        XCTAssertTrue(ReliabilityScopeAssessor.scopes(in: snapshot).isEmpty)
        let assessment = ReliabilityScopeAssessor.assess(.network(ssid: "Home"), snapshot: snapshot)
        XCTAssertEqual(assessment.assessment.grade, .insufficient)
        XCTAssertNil(assessment.assessment.score)
        XCTAssertTrue(assessment.recurring.isEmpty)
    }
}
