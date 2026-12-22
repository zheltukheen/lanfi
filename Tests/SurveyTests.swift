import XCTest

final class SurveyTests: XCTestCase {
    func testFailedImageWriteLeavesPreviousProjectReadable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Original")
        try store.save(project, imageData: nil)
        project.name = "Changed"
        project.imageFileName = "missing/plan.png"
        XCTAssertThrowsError(try store.save(project, imageData: Data([1])))
        XCTAssertEqual(store.latestProject()?.name, "Original")
        XCTAssertNil(store.latestProject()?.imageFileName)
    }

    func testSurveyRoundTripWithFloorPlanData() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-survey-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        project.imageFileName = "floorplan.png"
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.25, y: 0.5, rssi: -55, ssid: "Office",
                bssid: "00:1A:2B:11:22:33", recordedAt: Date(timeIntervalSince1970: 100)
            )
        ]
        let image = Data([0x89, 0x50, 0x4E, 0x47])
        try store.save(project, imageData: image)

        let latest = try XCTUnwrap(store.latestProject())
        XCTAssertEqual(latest.name, "Office")
        XCTAssertEqual(latest.samples.count, 1)
        XCTAssertEqual(latest.samples.first?.rssi, -55)
        XCTAssertEqual(store.imageData(for: latest), image)
    }

    func testCutoutContainsOnlyItsInterior() {
        let cutout = SurveyCutout.new(points: [
            SurveyPoint(x: 0.2, y: 0.2), SurveyPoint(x: 0.4, y: 0.2),
            SurveyPoint(x: 0.4, y: 0.4), SurveyPoint(x: 0.2, y: 0.4),
        ])
        XCTAssertTrue(cutout.contains(x: 0.3, y: 0.3))
        XCTAssertFalse(cutout.contains(x: 0.1, y: 0.3))
        XCTAssertFalse(cutout.contains(x: 0.5, y: 0.3))
        XCTAssertFalse(SurveyCutout.new(points: []).contains(x: 0.3, y: 0.3))
    }

    func testProjectDecodesWithoutCutouts() throws {
        var project = SurveyProject.new(name: "No cutouts")
        project.imageFileName = nil
        let encoded = try JSONEncoder().encode(project)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "cutouts")
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(SurveyProject.self, from: old)
        XCTAssertTrue(decoded.cutouts.isEmpty)
    }

    func testSampleDecodesWithoutPointMeasurement() throws {
        let json = """
            {"id":"\(UUID().uuidString)","x":0.2,"y":0.3,"rssi":-61,"ssid":"Office",
             "bssid":"00:1A:2B:11:22:33","recordedAt":0}
            """
        let sample = try JSONDecoder().decode(SurveySample.self, from: Data(json.utf8))
        XCTAssertNil(sample.downloadMbps)
        XCTAssertNil(sample.latencyMilliseconds)
        XCTAssertNil(sample.measuredAt)
    }

    func testSampleCarriesPointMeasurement() throws {
        let sample = SurveySample(
            id: UUID(), x: 0.2, y: 0.3, rssi: -61, ssid: "Office",
            bssid: "00:1A:2B:11:22:33", recordedAt: Date(timeIntervalSince1970: 1),
            downloadMbps: 420, latencyMilliseconds: 8.5, measuredAt: Date(timeIntervalSince1970: 2))
        let decoded = try JSONDecoder().decode(
            SurveySample.self, from: JSONEncoder().encode(sample))
        XCTAssertEqual(decoded.downloadMbps, 420)
        XCTAssertEqual(decoded.latencyMilliseconds, 8.5)
        XCTAssertNotNil(decoded.measuredAt)
    }

    func testPerBandFloorOverridesTheGeneralOne() {
        var requirement = SurveyRequirement(
            isEnabled: true, minRSSI: -70, minRSSIByBand: ["5GHz": -62])
        let on5 = SurveySample(
            id: UUID(), x: 0.1, y: 0.1, rssi: -65, ssid: "Lab",
            bssid: "AA:00:00:00:00:01", recordedAt: Date(), band: .band5)
        let on24 = SurveySample(
            id: UUID(), x: 0.2, y: 0.1, rssi: -65, ssid: "Lab",
            bssid: "AA:00:00:00:00:02", recordedAt: Date(), band: .band24)
        let report = SurveyValidator.evaluate(
            samples: [on5, on24], requirement: requirement)
        XCTAssertEqual(report?.evaluated, 2)
        XCTAssertEqual(report?.failures.count, 1)
        XCTAssertEqual(report?.failures.first?.sampleID, on5.id)
        XCTAssertTrue(requirement.summary.contains("5GHz ≥ -62 dBm"))

        requirement.minRSSIByBand = nil
        XCTAssertEqual(requirement.minimumRSSI(band: "5GHz"), -70)
        XCTAssertEqual(requirement.minimumRSSI(band: nil), -70)
    }

    func testSNRFloorUsesThePointsNoiseAndSkipsUnknown() {
        let requirement = SurveyRequirement(
            isEnabled: true, minRSSI: -90, minSNR: 25)
        let good = SurveySample(
            id: UUID(), x: 0.1, y: 0.1, rssi: -55, ssid: "Lab",
            bssid: "AA:00:00:00:00:01", recordedAt: Date(), noiseDbm: -92)
        let noisy = SurveySample(
            id: UUID(), x: 0.2, y: 0.1, rssi: -55, ssid: "Lab",
            bssid: "AA:00:00:00:00:02", recordedAt: Date(), noiseDbm: -70)
        let unknown = SurveySample(
            id: UUID(), x: 0.3, y: 0.1, rssi: -55, ssid: "Lab",
            bssid: "AA:00:00:00:00:03", recordedAt: Date())
        let report = SurveyValidator.evaluate(
            samples: [good, noisy, unknown], requirement: requirement)
        XCTAssertEqual(report?.failures.count, 1)
        XCTAssertEqual(report?.failures.first?.sampleID, noisy.id)
        XCTAssertEqual(report?.unmeasuredSNR, 1)
        XCTAssertTrue(requirement.summary.contains("SNR ≥ 25 dB"))
    }

    func testRequirementDecodesWithoutPerBandFloors() throws {
        let json = #"{"id":"1B4E28BA-2FA1-11D2-883F-0016D3CCA427","isEnabled":true,"minRSSI":-68}"#
        let requirement = try JSONDecoder().decode(
            SurveyRequirement.self, from: Data(json.utf8))
        XCTAssertEqual(requirement.minRSSI, -68)
        XCTAssertNil(requirement.minRSSIByBand)
        XCTAssertEqual(requirement.minimumRSSI(band: "6GHz"), -68)
    }

    func testNewProjectStartsEmpty() {
        let project = SurveyProject.new()
        XCTAssertTrue(project.samples.isEmpty)
        XCTAssertNil(project.imageFileName)
        XCTAssertFalse(project.name.isEmpty)
    }
}
