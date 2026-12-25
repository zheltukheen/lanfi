import XCTest

@MainActor
final class SurveyExitTests: XCTestCase {
    private struct InjectedFailure: Error {}

    private func makeTempDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-survey-exit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func testFiftyFloorsTwentyPointEditsAndFloorSwitchDoNotReadCatalogAgain() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var catalogReads = 0
        let store = SurveyStore(
            directory: directory,
            hooks: SurveyStore.Hooks(onProjectsRead: { catalogReads += 1 }))
        for index in 0..<50 {
            var project = SurveyProject.new(name: "Floor \(index)")
            project.updatedAt = Date(timeIntervalSince1970: Double(1_000 + index))
            try store.save(project, imageData: nil)
        }

        let viewModel = SurveyViewModel(store: store)
        XCTAssertEqual(catalogReads, 1)
        let readsAfterInit = catalogReads
        let editedID = viewModel.project.id
        let network = makeNetwork(
            id: "survey-network", ssid: "Office", band: .band5, channel: 36)
        for index in 0..<20 {
            viewModel.addSample(
                x: Double(index) / 20.0, y: 0.5, network: network)
        }
        XCTAssertTrue(viewModel.save())
        let other = try XCTUnwrap(viewModel.projects.first { $0.id != editedID })
        viewModel.selectProject(id: other.id)
        XCTAssertEqual(catalogReads, readsAfterInit)

        let persisted = try XCTUnwrap(
            SurveyStore(directory: directory).projects().first { $0.id == editedID })
        XCTAssertEqual(persisted.samples.count, 20)
    }

    func testFailedWriteStaysDirtyAndExitPromptCanCancelOrRetry() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        final class WriteGate {
            var shouldFail = true
        }
        let gate = WriteGate()
        let store = SurveyStore(
            directory: directory,
            hooks: SurveyStore.Hooks(beforeJSONCommit: {
                if gate.shouldFail { throw InjectedFailure() }
            }))
        var seed = SurveyProject.new(name: "Office")
        seed.updatedAt = Date(timeIntervalSince1970: 1_000)
        gate.shouldFail = false
        try store.save(seed, imageData: nil)
        gate.shouldFail = true

        let viewModel = SurveyViewModel(store: store)
        let network = makeNetwork(
            id: "survey-network", ssid: "Office", band: .band5, channel: 36)
        viewModel.addSample(x: 0.4, y: 0.6, network: network)
        XCTAssertTrue(viewModel.hasPendingWrite)

        var prompts: [String] = []
        viewModel.retryPrompt = { message in
            prompts.append(message)
            return false
        }
        XCTAssertFalse(viewModel.prepareForExit())
        XCTAssertEqual(prompts.count, 1)
        XCTAssertTrue(viewModel.hasPendingWrite)
        XCTAssertEqual(viewModel.samples.count, 1)
        XCTAssertTrue(try XCTUnwrap(store.latestProject()).samples.isEmpty)

        var retryCount = 0
        viewModel.retryPrompt = { message in
            prompts.append(message)
            retryCount += 1
            if retryCount == 1 { return true }
            gate.shouldFail = false
            return true
        }
        XCTAssertTrue(viewModel.prepareForExit())
        XCTAssertFalse(viewModel.hasPendingWrite)
        XCTAssertEqual(prompts.count, 3)
        XCTAssertEqual(try XCTUnwrap(store.latestProject()).samples.count, 1)
        XCTAssertEqual(try XCTUnwrap(SurveyStore(directory: directory).latestProject()).samples.count, 1)
    }

    func testExitWithoutPendingWriteDoesNotPrompt() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SurveyStore(directory: directory)
        try store.save(SurveyProject.new(name: "Saved"), imageData: nil)
        let viewModel = SurveyViewModel(store: store)
        var prompted = false
        viewModel.retryPrompt = { _ in
            prompted = true
            return false
        }
        XCTAssertTrue(viewModel.prepareForExit())
        XCTAssertFalse(prompted)
        XCTAssertFalse(viewModel.hasPendingWrite)
    }
}
