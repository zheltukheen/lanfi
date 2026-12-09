import XCTest

final class SurveyZoneTests: XCTestCase {
    private func project(zones: [SurveyZone], samples: [SurveySample] = []) -> SurveyProject {
        var project = SurveyProject.new(name: "HQ")
        project.planWidthMeters = 20
        project.planHeightMeters = 20
        project.zones = zones
        project.samples = samples
        return project
    }

    private func sample(x: Double, y: Double, rssi: Int = -55) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: y, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date())
    }

    func testContainmentAndArea() {
        let zone = SurveyZone.new(
            name: "Reception",
            points: [
                SurveyPoint(x: 0.1, y: 0.1), SurveyPoint(x: 0.4, y: 0.1),
                SurveyPoint(x: 0.4, y: 0.4), SurveyPoint(x: 0.1, y: 0.4),
            ])
        XCTAssertTrue(zone.contains(x: 0.25, y: 0.25))
        XCTAssertFalse(zone.contains(x: 0.6, y: 0.6))
        XCTAssertFalse(zone.contains(x: 0.05, y: 0.25))
        // 0.3 × 0.3 of a 20 × 20 m plan is 36 m².
        XCTAssertEqual(
            zone.areaSquareMeters(planWidthMeters: 20, planHeightMeters: 20), 36,
            accuracy: 0.001)
    }

    func testDegenerateShapeHasNoAreaAndContainsNothing() {
        let zone = SurveyZone.new(
            name: "Line", points: [SurveyPoint(x: 0, y: 0), SurveyPoint(x: 1, y: 1)])
        XCTAssertFalse(zone.contains(x: 0.5, y: 0.5))
        XCTAssertEqual(zone.areaSquareMeters(planWidthMeters: 20, planHeightMeters: 20), 0)
    }

    func testSummaryCountsOnlyThePointsInside() {
        let zone = SurveyZone.new(
            name: "West",
            points: [
                SurveyPoint(x: 0, y: 0), SurveyPoint(x: 0.5, y: 0),
                SurveyPoint(x: 0.5, y: 1), SurveyPoint(x: 0, y: 1),
            ])
        let project = project(
            zones: [zone],
            samples: [
                sample(x: 0.2, y: 0.5, rssi: -60), sample(x: 0.4, y: 0.5, rssi: -70),
                sample(x: 0.8, y: 0.5, rssi: -40),
            ])
        let summary = try? XCTUnwrap(SurveyZoneReport.summaries(project: project).first)
        XCTAssertEqual(summary?.sampleCount, 2)
        XCTAssertEqual(summary?.averageRSSI, -65)
        XCTAssertEqual(summary?.weakestRSSI, -70)
        XCTAssertNil(summary?.isPassing, "no requirement means no verdict")
    }

    func testRequirementFailsTheZoneWithOneBadPoint() {
        var project = project(
            zones: [
                SurveyZone.new(
                    name: "West",
                    points: [
                        SurveyPoint(x: 0, y: 0), SurveyPoint(x: 0.5, y: 0),
                        SurveyPoint(x: 0.5, y: 1), SurveyPoint(x: 0, y: 1),
                    ])
            ],
            samples: [sample(x: 0.2, y: 0.5, rssi: -60), sample(x: 0.4, y: 0.5, rssi: -80)])
        project.requirement = SurveyRequirement(isEnabled: true, minRSSI: -75)
        let summaries = SurveyZoneReport.summaries(project: project)
        XCTAssertEqual(summaries.first?.failingCount, 1)
        XCTAssertEqual(summaries.first?.isPassing, false)
        XCTAssertEqual(SurveyZoneReport.passingCount(project: project).total, 1)
        XCTAssertEqual(SurveyZoneReport.passingCount(project: project).passing, 0)
    }

    func testZoneSurvivesAProjectRoundTripAndOlderFilesStayEmpty() throws {
        var project = project(zones: [
            SurveyZone.new(
                name: "Meeting room",
                points: [
                    SurveyPoint(x: 0.1, y: 0.1), SurveyPoint(x: 0.3, y: 0.1),
                    SurveyPoint(x: 0.3, y: 0.3),
                ])
        ])
        project.updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(SurveyProject.self, from: encoder.encode(project))
        XCTAssertEqual(decoded.zones, project.zones)

        // A file written before zones existed must still open.
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoder.encode(project)) as? [String: Any])
        object.removeValue(forKey: "zones")
        let legacy = try decoder.decode(
            SurveyProject.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(legacy.zones.isEmpty)
    }
}
