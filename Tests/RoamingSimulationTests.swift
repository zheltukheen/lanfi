import XCTest

/// G13: the roaming simulation counts a predicted roam when the better AP wins
/// by the margin, and flags weak points instead of pretending coverage is fine.
final class RoamingSimulationTests: XCTestCase {
    private func project() -> SurveyProject {
        var project = SurveyProject.new(name: "Roam")
        project.planWidthMeters = 20
        project.planHeightMeters = 10
        project.accessPoints = [
            SurveyAccessPoint.new(x: 0.1, y: 0.5, band: "5GHz", channel: 36, txPowerDbm: 20),
            SurveyAccessPoint.new(x: 0.9, y: 0.5, band: "5GHz", channel: 36, txPowerDbm: 20),
        ]
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.05, y: 0.5, rssi: -50, ssid: "Lab",
                bssid: "AA:00:00:00:00:01", recordedAt: Date(timeIntervalSince1970: 1)),
            SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: -60, ssid: "Lab",
                bssid: "AA:00:00:00:00:01", recordedAt: Date(timeIntervalSince1970: 2)),
            SurveySample(
                id: UUID(), x: 0.95, y: 0.5, rssi: -50, ssid: "Lab",
                bssid: "AA:00:00:00:00:02", recordedAt: Date(timeIntervalSince1970: 3)),
        ]
        return project
    }

    func testWalkStartsOnTheNearerAPAndRoamsOnce() throws {
        let project = project()
        let simulation = try XCTUnwrap(RoamingSimulator.simulate(project: project))
        XCTAssertEqual(simulation.steps.count, 3)
        XCTAssertEqual(simulation.roams, 1)
        XCTAssertEqual(simulation.steps.first?.servingAccessPointID, project.accessPoints[0].id)
        XCTAssertEqual(simulation.steps.last?.servingAccessPointID, project.accessPoints[1].id)
        XCTAssertTrue(simulation.summary.contains("roams"))
    }

    func testWithoutPlacedAPsThereIsNoSimulation() {
        var project = SurveyProject.new(name: "Empty")
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.1, y: 0.1, rssi: -60, ssid: "Lab",
                bssid: "AA:00:00:00:00:01", recordedAt: Date())
        ]
        XCTAssertNil(RoamingSimulator.simulate(project: project))
    }

    func testFarAwayAPCountsAsWeakPoint() throws {
        var project = SurveyProject.new(name: "Weak")
        project.planWidthMeters = 40
        project.accessPoints = [
            SurveyAccessPoint.new(x: 0.01, y: 0.5, band: "5GHz", channel: 36, txPowerDbm: 5)
        ]
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.99, y: 0.5, rssi: -85, ssid: "Lab",
                bssid: "AA:00:00:00:00:01", recordedAt: Date())
        ]
        let simulation = try XCTUnwrap(RoamingSimulator.simulate(project: project))
        XCTAssertEqual(simulation.weakPoints, 1)
    }
}
