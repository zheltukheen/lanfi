import XCTest

final class SurveySnapshotTests: XCTestCase {
    private func project(
        name: String = "Office", samples: [SurveySample] = [], walls: [SurveyWall] = [],
        accessPoints: [SurveyAccessPoint] = [], requirement: SurveyRequirement = .off
    ) -> SurveyProject {
        var project = SurveyProject.new(name: name)
        project.samples = samples
        project.walls = walls
        project.accessPoints = accessPoints
        project.requirement = requirement
        return project
    }

    private func sample(rssi: Int) -> SurveySample {
        SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: rssi, ssid: "S", bssid: "B",
            recordedAt: Date(), band: .band5)
    }

    func testApplyingKeepsIdentityAndReplacesOverlays() {
        let current = project(name: "Floor 2")
        let saved = project(
            name: "Old name", samples: [sample(rssi: -60)],
            walls: [SurveyWall.new(x1: 0.1, y1: 0.1, x2: 0.9, y2: 0.9)],
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)])
        let snapshot = SurveySnapshot(name: "Before", project: saved)
        let restored = snapshot.applying(to: current)
        XCTAssertEqual(restored.id, current.id)
        XCTAssertEqual(restored.name, "Floor 2")
        XCTAssertEqual(restored.floorLevel, current.floorLevel)
        XCTAssertEqual(restored.samples, saved.samples)
        XCTAssertEqual(restored.walls, saved.walls)
        XCTAssertEqual(restored.accessPoints, saved.accessPoints)
    }

    func testStoreRoundTripsAndCaps() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-snapshots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveySnapshotStore(directory: directory)
        let snapshots = (0..<60).map { index in
            SurveySnapshot(
                name: "Run \(index)", savedAt: Date(timeIntervalSince1970: Double(index)),
                project: project())
        }
        store.save(snapshots)
        let loaded = store.load()
        XCTAssertEqual(loaded.count, SurveySnapshot.maximumCount)
        XCTAssertEqual(loaded.first?.name, "Run 59")
    }

    func testSummaryAndDeltas() {
        let current = project(samples: [sample(rssi: -70), sample(rssi: -72)])
        let saved = project(
            samples: [sample(rssi: -50), sample(rssi: -52), sample(rssi: -54)],
            walls: [SurveyWall.new(x1: 0, y1: 0, x2: 1, y2: 1)],
            accessPoints: [SurveyAccessPoint.new(x: 0.5, y: 0.5)])
        let summary = SurveySnapshotSummary(project: saved)
        XCTAssertEqual(summary.sampleCount, 3)
        XCTAssertEqual(summary.averageRSSI, -52)
        XCTAssertEqual(summary.wallCount, 1)
        XCTAssertEqual(summary.accessPointCount, 1)

        let deltas = SurveySnapshotSummary.deltas(
            snapshot: summary, current: SurveySnapshotSummary(project: current))
        XCTAssertTrue(deltas.contains { $0.contains("+1") && $0.contains("points") })
        XCTAssertTrue(deltas.contains { $0.contains("+19") && $0.contains("dBm") })
        XCTAssertTrue(deltas.contains { $0.contains("walls") })
        XCTAssertTrue(deltas.contains { $0.contains("APs") })
    }

    func testSummaryFlagsARequirementVerdict() {
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        requirement.minRSSI = -60
        let failing = project(samples: [sample(rssi: -80)], requirement: requirement)
        XCTAssertEqual(SurveySnapshotSummary(project: failing).passing, false)
        let passing = project(samples: [sample(rssi: -50)], requirement: requirement)
        XCTAssertEqual(SurveySnapshotSummary(project: passing).passing, true)
        XCTAssertNil(SurveySnapshotSummary(project: project()).passing)
    }
}
