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
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000), band: .band5)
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

    @MainActor
    func testFailedSnapshotWritePreservesPreviousList() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveySnapshotStore(directory: directory)
        let model = SurveyViewModel(store: SurveyStore(directory: directory), snapshotStore: store)
        XCTAssertTrue(model.saveSnapshot(named: "Before"))
        let previous = model.snapshots
        let file = directory.appendingPathComponent("survey-snapshots.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        XCTAssertFalse(model.saveSnapshot(named: "After"))
        XCTAssertEqual(model.snapshots, previous)
        model.deleteSnapshot(id: previous[0].id)
        XCTAssertEqual(model.snapshots, previous)
    }

    @MainActor
    func testRestoreAfterRestartAndFailedExport() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        let snapshots = SurveySnapshotStore(directory: directory)
        let original = project(samples: [sample(rssi: -55)])
        _ = try store.save(original, imageData: nil)
        let model = SurveyViewModel(store: store, snapshotStore: snapshots)
        XCTAssertTrue(model.saveSnapshot(named: "Before"))
        model.clearSamples()
        let reopened = SurveyViewModel(store: store, snapshotStore: snapshots)
        XCTAssertTrue(reopened.project.samples.isEmpty)
        let saved = try XCTUnwrap(reopened.snapshots.first)
        reopened.restore(saved)
        XCTAssertEqual(reopened.project.samples, original.samples)
        reopened.writeExport(Data([1]), to: directory, success: "Saved")
        XCTAssertNotEqual(reopened.statusMessage, "Saved")
        XCTAssertEqual(store.latestProject()?.samples, original.samples)
        reopened.deleteSnapshot(id: saved.id)
        XCTAssertTrue(snapshots.load().isEmpty)
    }

    func testStoreRoundTripsAndCaps() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-snapshots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveySnapshotStore(directory: directory)
        let snapshots = (0..<60).map { index in
            SurveySnapshot(
                name: "Run \(index)", savedAt: Date(timeIntervalSince1970: Double(index)),
                project: project())
        }
        try store.save(snapshots)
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
