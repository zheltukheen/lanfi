import XCTest

final class SurveyTests: XCTestCase {
    func testMissingSurveyRadioDoesNotSelectAnotherAccessPoint() {
        let original = makeNetwork(id: "one", bssid: "AA:00:00:00:00:01", ssid: "Office")
        let other = makeNetwork(id: "two", bssid: "AA:00:00:00:00:02", ssid: "Office")
        let selection = SurveyNetworkSelection(original)
        XCTAssertNil(selection.observation(in: [other]))
        XCTAssertEqual(selection.observation(in: [other, original]), original)
        let sample = SurveySample(
            id: UUID(), x: 0.5, y: 0.5, rssi: -60, ssid: original.ssid,
            bssid: original.bssid, recordedAt: Date())
        XCTAssertTrue(selection.matches(sample))
        XCTAssertFalse(SurveyNetworkSelection(other).matches(sample))
    }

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

    @MainActor
    func testPointMeasurementRejectsGatewayChange() async throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: -55, ssid: "Office",
                bssid: "AA:BB:CC:DD:EE:01", recordedAt: Date())
        ]
        try store.save(project, imageData: nil)
        let model = SurveyViewModel(store: store, snapshotStore: SurveySnapshotStore(directory: directory))
        let contexts = ContextSequence()
        contexts.values = [
            SurveyMeasurementContext(
                interfaceName: "en0", ssid: "Office", bssid: "AA:BB:CC:DD:EE:01",
                band: .band5, channel: 36, gateway: "192.168.1.1", capturedAt: Date(timeIntervalSince1970: 1_000)),
            SurveyMeasurementContext(
                interfaceName: "en0", ssid: "Office", bssid: "AA:BB:CC:DD:EE:01",
                band: .band5, channel: 36, gateway: "192.168.1.254", capturedAt: Date(timeIntervalSince1970: 1_000)),
        ]
        model.measurementContextProvider = { contexts.next() }
        model.throughputRunner = { _ in
            ThroughputReport(
                downloadMbps: 200, uploadMbps: 20, latencyMilliseconds: 8,
                responsiveness: 500, testedAt: Date())
        }
        model.gatewayPingRunner = { nil }
        model.measureLastSample()
        await waitUntil { !model.isMeasuringPoint }
        let saved = try XCTUnwrap(store.latestProject()?.samples.first)
        XCTAssertNil(saved.downloadMbps)
        XCTAssertNil(saved.latencyMilliseconds)
        XCTAssertNil(saved.measurementContext)
        XCTAssertTrue(model.statusMessage.contains("Network changed"))
    }

    @MainActor
    func testPointMeasurementStoresMatchingContext() async throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: -55, ssid: "Office",
                bssid: "AA:BB:CC:DD:EE:01", recordedAt: Date())
        ]
        try store.save(project, imageData: nil)
        let model = SurveyViewModel(store: store, snapshotStore: SurveySnapshotStore(directory: directory))
        let context = SurveyMeasurementContext(
            interfaceName: "en0", ssid: "Office", bssid: "AA:BB:CC:DD:EE:01",
            band: .band5, channel: 36, gateway: "192.168.1.1", capturedAt: Date(timeIntervalSince1970: 1_000))
        model.measurementContextProvider = { context }
        model.throughputRunner = { _ in
            ThroughputReport(
                downloadMbps: 200, uploadMbps: 20, latencyMilliseconds: 8,
                responsiveness: 500, testedAt: Date())
        }
        model.gatewayPingRunner = { nil }
        model.measureLastSample()
        await waitUntil { !model.isMeasuringPoint }
        let saved = try XCTUnwrap(store.latestProject()?.samples.first)
        XCTAssertEqual(saved.downloadMbps, 200)
        XCTAssertEqual(saved.measurementContext, context)
    }

    @MainActor
    private final class ContextSequence {
        var values: [SurveyMeasurementContext] = []
        var index = 0
        func next() -> SurveyMeasurementContext {
            defer { index += 1 }
            return values[min(index, values.count - 1)]
        }
    }

    @MainActor
    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    private struct InjectedFailure: Error {}

    private func makeTempDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-survey-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func testPublishFailureBetweenImageAndJSONKeepsOldPairAndRestartLoadsIt() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        var failNext = false
        let store = SurveyStore(
            directory: directory,
            hooks: SurveyStore.Hooks(beforeJSONCommit: {
                if failNext {
                    failNext = false
                    throw InjectedFailure()
                }
            }))
        var project = SurveyProject.new(name: "Original")
        project.imageFileName = "floorplan-\(project.id.uuidString).png"
        let oldImage = Data([0x89, 0x50, 0x4E, 0x47, 1])
        try store.save(project, imageData: oldImage)

        let oldName = try XCTUnwrap(project.imageFileName)
        var draft = project
        draft.name = "Changed"
        draft.imageFileName = store.newImageFileName(for: project.id)
        let newName = try XCTUnwrap(draft.imageFileName)
        let newImage = Data([0x89, 0x50, 0x4E, 0x47, 2])
        failNext = true
        XCTAssertThrowsError(try store.save(draft, imageData: newImage))

        let restarted = SurveyStore(directory: directory)
        let latest = try XCTUnwrap(restarted.latestProject())
        XCTAssertEqual(latest.name, "Original")
        XCTAssertEqual(latest.imageFileName, oldName)
        XCTAssertEqual(restarted.imageData(for: latest), oldImage)
        let folder = directory.appendingPathComponent(project.id.uuidString, isDirectory: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(newName).path))
    }

    func testRetryAfterFailedPublishCommitsNewPair() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        var failNext = false
        let store = SurveyStore(
            directory: directory,
            hooks: SurveyStore.Hooks(beforeJSONCommit: {
                if failNext {
                    failNext = false
                    throw InjectedFailure()
                }
            }))
        var project = SurveyProject.new(name: "Original")
        project.imageFileName = "floorplan-\(project.id.uuidString).png"
        let oldName = try XCTUnwrap(project.imageFileName)
        try store.save(project, imageData: Data([1, 1]))

        var draft = project
        draft.name = "Changed"
        draft.imageFileName = store.newImageFileName(for: project.id)
        draft.samples = [
            SurveySample(
                id: UUID(), x: 0.4, y: 0.6, rssi: -58, ssid: "Office",
                bssid: "00:1A:2B:11:22:33", recordedAt: Date(timeIntervalSince1970: 20))
        ]
        let newName = try XCTUnwrap(draft.imageFileName)
        failNext = true
        XCTAssertThrowsError(try store.save(draft, imageData: Data([2, 2])))
        try store.save(draft, imageData: Data([2, 2]))

        let latest = try XCTUnwrap(SurveyStore(directory: directory).latestProject())
        XCTAssertEqual(latest.name, "Changed")
        XCTAssertEqual(latest.imageFileName, newName)
        XCTAssertEqual(latest.samples.count, 1)
        XCTAssertEqual(store.imageData(for: latest), Data([2, 2]))
        let folder = directory.appendingPathComponent(project.id.uuidString, isDirectory: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(oldName).path))
    }

    func testPointEditDoesNotRewriteFloorPlanImage() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        project.imageFileName = store.newImageFileName(for: project.id)
        let image = Data([0x89, 0x50, 0x4E, 0x47, 3])
        try store.save(project, imageData: image)
        let name = try XCTUnwrap(project.imageFileName)
        let imageURL = directory.appendingPathComponent(project.id.uuidString).appendingPathComponent(name)
        let attributesBefore = try FileManager.default.attributesOfItem(atPath: imageURL.path)
        let modifiedBefore = try XCTUnwrap(attributesBefore[.modificationDate] as? Date)

        project.samples = [
            SurveySample(
                id: UUID(), x: 0.2, y: 0.8, rssi: -62, ssid: "Office",
                bssid: "00:1A:2B:11:22:33", recordedAt: Date(timeIntervalSince1970: 30))
        ]
        project.updatedAt = Date(timeIntervalSince1970: 100)
        try store.save(project, imageData: nil)

        let latest = try XCTUnwrap(store.latestProject())
        XCTAssertEqual(latest.samples.count, 1)
        XCTAssertEqual(latest.imageFileName, name)
        XCTAssertEqual(store.imageData(for: latest), image)
        let attributesAfter = try FileManager.default.attributesOfItem(atPath: imageURL.path)
        XCTAssertEqual(try XCTUnwrap(attributesAfter[.modificationDate] as? Date), modifiedBefore)
        let files = try FileManager.default.contentsOfDirectory(atPath: imageURL.deletingLastPathComponent().path)
            .filter { $0.hasSuffix(".png") }
        XCTAssertEqual(files, [name])
    }

    func testImageStateDistinguishesNoneAndMissing() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "No image")
        try store.save(project, imageData: nil)
        XCTAssertEqual(store.imageState(for: project), .none)
        XCTAssertNil(store.imageData(for: project))

        project.imageFileName = store.newImageFileName(for: project.id)
        let name = try XCTUnwrap(project.imageFileName)
        try store.save(project, imageData: Data([9]))
        XCTAssertEqual(store.imageState(for: project), .present(Data([9])))
        let imageURL = directory.appendingPathComponent(project.id.uuidString).appendingPathComponent(name)
        try FileManager.default.removeItem(at: imageURL)
        XCTAssertEqual(store.imageState(for: project), .missing(name))
    }

    func testCleanupKeepsSnapshotAndOnlyOwnedImages() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        let legacyName = "floorplan-\(project.id.uuidString).png"
        project.imageFileName = legacyName
        try store.save(project, imageData: Data([1]))
        let folder = directory.appendingPathComponent(project.id.uuidString, isDirectory: true)

        let snapshotName = "floorplan-\(project.id.uuidString)-snapshot.png"
        let snapshotURL = folder.appendingPathComponent(snapshotName)
        try Data([4]).write(to: snapshotURL)
        let arbitrary = folder.appendingPathComponent("floorplan.png")
        try Data([5]).write(to: arbitrary)
        let foreignFolder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: foreignFolder, withIntermediateDirectories: true)
        let foreign = foreignFolder.appendingPathComponent(legacyName)
        try Data([6]).write(to: foreign)

        let newName = store.newImageFileName(for: project.id)
        project.imageFileName = newName
        try store.save(project, imageData: Data([7]), preservingImageNames: [snapshotName])

        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(legacyName).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(newName).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: snapshotURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: arbitrary.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: foreign.path))
    }

    func testCatalogUpsertUpdatesOneEntryAndSortsByUpdate() {
        let base = Date(timeIntervalSince1970: 1000)
        let projects = (0..<50).map { index -> SurveyProject in
            var project = SurveyProject.new(name: "Floor \(index)")
            project.updatedAt = base.addingTimeInterval(Double(-index))
            return project
        }
        var catalog = SurveyCatalog(projects: projects)
        XCTAssertEqual(catalog.projects.count, 50)
        var edited = catalog.projects[20]
        edited.samples = [
            SurveySample(
                id: UUID(), x: 0.5, y: 0.5, rssi: -50, ssid: "Lab",
                bssid: "AA:00:00:00:00:01", recordedAt: Date())
        ]
        edited.updatedAt = base.addingTimeInterval(10)
        catalog.upsert(edited)
        XCTAssertEqual(catalog.projects.count, 50)
        XCTAssertEqual(catalog.projects.first?.id, edited.id)
        XCTAssertEqual(catalog.projects.first?.samples.count, 1)
        XCTAssertEqual(Set(catalog.projects.map(\.id)).count, 50)
        for index in 1..<catalog.projects.count {
            XCTAssertGreaterThanOrEqual(
                catalog.projects[index - 1].updatedAt, catalog.projects[index].updatedAt)
        }
    }

    func testReplacingPlanKeepsSamplesAndCalibration() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        var project = SurveyProject.new(name: "Office")
        project.planWidthMeters = 18
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.3, y: 0.7, rssi: -60, ssid: "Office",
                bssid: "00:1A:2B:11:22:33", recordedAt: Date(timeIntervalSince1970: 1))
        ]
        project.imageFileName = store.newImageFileName(for: project.id)
        try store.save(project, imageData: Data([1]))
        let newName = store.newImageFileName(for: project.id)
        project.imageFileName = newName
        try store.save(project, imageData: Data([2]))

        let latest = try XCTUnwrap(store.latestProject())
        XCTAssertEqual(latest.imageFileName, newName)
        XCTAssertEqual(store.imageData(for: latest), Data([2]))
        XCTAssertEqual(latest.samples.count, 1)
        XCTAssertEqual(latest.samples.first?.x, 0.3)
        XCTAssertEqual(latest.planWidthMeters, 18)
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
