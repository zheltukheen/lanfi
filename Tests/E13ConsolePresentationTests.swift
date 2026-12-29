import XCTest

final class ToolRunnerE13Tests: XCTestCase {
    func testEmptyOutputAndSuccessfulExit() async {
        let result = await ToolRunner.run(
            executable: "/bin/sh", arguments: ["-c", "exit 0"], timeout: 5)
        XCTAssertEqual(result.outcome, .completed(exitCode: 0))
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.stdout, "")
        XCTAssertEqual(
            ToolConsolePresentation.outputText(for: result), String(localized: "(no output)"))
    }

    func testNonZeroExitKeepsStdoutAndStderrSeparate() async {
        let result = await ToolRunner.run(
            executable: "/bin/sh", arguments: ["-c", "echo out; echo err >&2; exit 7"], timeout: 5)
        XCTAssertEqual(result.outcome, .completed(exitCode: 7))
        XCTAssertFalse(result.isSuccess)
        XCTAssertTrue(result.stdout.contains("out"))
        XCTAssertTrue(result.stderr.contains("err"))
        let text = ToolConsolePresentation.outputText(for: result)
        XCTAssertTrue(text.contains("out"))
        XCTAssertTrue(text.contains("err"))
        XCTAssertTrue(text.contains("--- stderr ---"))
    }

    func testMissingExecutableReportsLaunchFailure() async {
        let result = await ToolRunner.run(
            executable: "/nonexistent/lanfi-tool-\(UUID().uuidString)", arguments: [], timeout: 2)
        guard case .launchFailed(let message) = result.outcome else {
            return XCTFail("Expected a launch failure, got \(result.outcome)")
        }
        XCTAssertFalse(message.isEmpty)
        XCTAssertTrue(result.stdout.isEmpty)
        let text = ToolConsolePresentation.outputText(for: result)
        XCTAssertTrue(text.contains(message))
    }

    func testTimeoutKeepsPartialOutput() async {
        let started = Date()
        let result = await ToolRunner.run(
            executable: "/bin/sh", arguments: ["-c", "echo partial; exec sleep 30"], timeout: 0.4)
        XCTAssertLessThan(Date().timeIntervalSince(started), 6)
        XCTAssertEqual(result.outcome, .timedOut(0.4))
        XCTAssertTrue(result.stdout.contains("partial"))
        let text = ToolConsolePresentation.outputText(for: result)
        XCTAssertTrue(text.contains("partial"))
        XCTAssertTrue(text.contains("Timed out"))
    }

    func testCancellationKeepsPartialOutputAndEndsTheChild() async {
        let started = Date()
        let task = Task {
            await ToolRunner.run(
                executable: "/bin/sh", arguments: ["-c", "echo partial; exec sleep 30"],
                timeout: 30)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        task.cancel()
        let result = await task.value
        XCTAssertLessThan(Date().timeIntervalSince(started), 6)
        XCTAssertEqual(result.outcome, .cancelled)
        XCTAssertTrue(result.stdout.contains("partial"))
        XCTAssertTrue(ToolConsolePresentation.outputText(for: result).contains("cancelled"))
    }

    func testLargeOutputDoesNotBlockTheChild() async {
        let script =
            "i=0; while [ $i -lt 6000 ]; do printf '%0100d\\n' \"$i\"; i=$((i+1)); done"
        let result = await ToolRunner.run(
            executable: "/bin/sh", arguments: ["-c", script], timeout: 15)
        XCTAssertEqual(result.outcome, .completed(exitCode: 0))
        XCTAssertGreaterThan(result.stdout.count, 500_000)
        XCTAssertTrue(result.stderr.isEmpty)
    }
}

@MainActor
final class ToolConsolePresentationE13Tests: XCTestCase {
    private actor FakeRunner {
        private(set) var calls = 0
        let result: ToolRunResult
        let hold: Bool
        private var continuation: CheckedContinuation<ToolRunResult, Never>?

        init(result: ToolRunResult, hold: Bool = false) {
            self.result = result
            self.hold = hold
        }

        func run(_ executable: String, _ arguments: [String], _ timeout: TimeInterval)
            async -> ToolRunResult
        {
            calls += 1
            if hold {
                return await withCheckedContinuation { continuation = $0 }
            }
            if Task.isCancelled {
                return ToolRunResult(outcome: .cancelled, stdout: "partial", stderr: "")
            }
            return result
        }

        func finish() {
            let pending = continuation
            continuation = nil
            pending?.resume(returning: result)
        }
    }

    private actor SlowCancellingRunner {
        private(set) var calls = 0

        func run(_ executable: String, _ arguments: [String], _ timeout: TimeInterval)
            async -> ToolRunResult
        {
            calls += 1
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            if Task.isCancelled {
                return ToolRunResult(outcome: .cancelled, stdout: "partial", stderr: "")
            }
            return ToolRunResult(outcome: .completed(exitCode: 0), stdout: "done", stderr: "")
        }
    }

    private func fakeCatalog() -> [DiagnosticTool] {
        let ids = [
            "wdutil", "airport", "blueutil", "captive", "hostapd_cli", "iw_ssh", "hostapd_ssh",
            "custom",
        ]
        return ids.map { id in
            DiagnosticTool(
                id: id, title: "Title \(id)", icon: "terminal", category: "Category",
                description: "Purpose of \(id) with a long localized explanation.",
                candidates: ["/fake/\(id)"], arguments: ["--default"],
                installHint: id == "blueutil" ? "brew install blueutil" : nil,
                brewPackage: id == "blueutil" ? "blueutil" : nil)
        }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testCatalogHasAReadableFormForEveryID() {
        XCTAssertEqual(
            Set(ToolCatalog.all.map(\.id)),
            Set([
                "wdutil", "airport", "blueutil", "captive", "hostapd_cli", "iw_ssh",
                "hostapd_ssh", "custom",
            ]))
        let catalog = fakeCatalog()
        for tool in catalog {
            let model = ToolConsoleModel(
                toolID: tool.id, catalog: catalog, locate: { _ in "/fake/\(tool.id)" })
            let presentation = ToolConsolePresentation(
                tool: model.tool, executable: model.executable, arguments: model.arguments,
                output: model.output, running: model.running, startedAt: model.startedAt,
                finishedAt: model.finishedAt, lastResult: model.lastResult,
                isInstalling: model.isInstalling, installSucceeded: model.installSucceeded,
                installOutput: model.installOutput, errorMessage: model.errorMessage)
            XCTAssertEqual(presentation.titleText, "Title \(tool.id)")
            XCTAssertEqual(presentation.purposeText, tool.description)
            XCTAssertTrue(presentation.isAvailable)
            XCTAssertEqual(presentation.availabilityText, "/fake/\(tool.id)")
            XCTAssertEqual(presentation.status, .idle)
            XCTAssertEqual(presentation.statusText, String(localized: "No run yet"))
            XCTAssertEqual(presentation.lastResultText, String(localized: "No previous result"))
            XCTAssertEqual(model.arguments, "--default")
        }

        let missing = ToolConsoleModel(
            toolID: "blueutil", catalog: catalog, locate: { _ in nil })
        let missingOther = ToolConsoleModel(
            toolID: "wdutil", catalog: catalog, locate: { _ in nil })
        let bluePresentation = ToolConsolePresentation(
            tool: missing.tool, executable: missing.executable, arguments: missing.arguments,
            output: missing.output, running: missing.running, startedAt: missing.startedAt,
            finishedAt: missing.finishedAt, lastResult: missing.lastResult,
            isInstalling: missing.isInstalling, installSucceeded: missing.installSucceeded,
            installOutput: missing.installOutput, errorMessage: missing.errorMessage)
        let wdPresentation = ToolConsolePresentation(
            tool: missingOther.tool, executable: missingOther.executable,
            arguments: missingOther.arguments, output: missingOther.output,
            running: missingOther.running, startedAt: missingOther.startedAt,
            finishedAt: missingOther.finishedAt, lastResult: missingOther.lastResult,
            isInstalling: missingOther.isInstalling, installSucceeded: missingOther.installSucceeded,
            installOutput: missingOther.installOutput, errorMessage: missingOther.errorMessage)
        XCTAssertFalse(bluePresentation.isAvailable)
        XCTAssertEqual(bluePresentation.availabilityText, String(localized: "Not installed"))
        XCTAssertFalse(wdPresentation.isAvailable)
        XCTAssertEqual(wdPresentation.availabilityText, String(localized: "Not found"))
    }

    func testModelDistinguishesResultStatesAndRejectsDuplicateRun() async {
        let result = ToolRunResult(
            outcome: .completed(exitCode: 3), stdout: "visible output", stderr: "warning")
        let fake = FakeRunner(result: result, hold: true)
        let catalog = fakeCatalog()
        let model = ToolConsoleModel(
            toolID: "wdutil", catalog: catalog, locate: { _ in "/fake/wdutil" },
            runner: { executable, arguments, timeout in
                await fake.run(executable, arguments, timeout)
            })
        model.arguments = "\"hello world\" --flag"
        model.run()
        XCTAssertTrue(model.running)
        XCTAssertEqual(model.output, String(localized: "Running…"))
        model.run()
        for _ in 0..<100 {
            if await fake.calls == 1 { break }
            await Task.yield()
        }
        let calls = await fake.calls
        XCTAssertEqual(calls, 1)
        await fake.finish()
        await waitUntil { !model.running }
        XCTAssertEqual(model.lastResult, result)
        XCTAssertEqual(model.output, "visible output\n--- stderr ---\nwarning")
        XCTAssertNotNil(model.startedAt)
        XCTAssertNotNil(model.finishedAt)
        let presentation = ToolConsolePresentation(
            tool: model.tool, executable: model.executable, arguments: model.arguments,
            output: model.output, running: model.running, startedAt: model.startedAt,
            finishedAt: model.finishedAt, lastResult: model.lastResult,
            isInstalling: model.isInstalling, installSucceeded: model.installSucceeded,
            installOutput: model.installOutput, errorMessage: model.errorMessage)
        XCTAssertEqual(presentation.status, .completed(exitCode: 3))
        XCTAssertEqual(presentation.statusText, "Exit 3")
        XCTAssertTrue(presentation.lastResultText.contains("Last result"))
        XCTAssertTrue(presentation.canCopyOrSave)
        XCTAssertEqual(presentation.outputText, model.output)

        let launch = ToolConsolePresentation(
            tool: model.tool, executable: "/fake/wdutil", arguments: "", output: "",
            running: false, startedAt: nil, finishedAt: Date(),
            lastResult: ToolRunResult(outcome: .launchFailed("denied"), stdout: "", stderr: ""),
            isInstalling: false, installSucceeded: nil, installOutput: nil, errorMessage: nil)
        XCTAssertEqual(launch.status, .launchFailed("denied"))
        XCTAssertEqual(launch.statusText, String(localized: "Launch failed"))
        XCTAssertEqual(launch.statusDetailText, "denied")
        let timeout = ToolConsolePresentation(
            tool: model.tool, executable: "/fake/wdutil", arguments: "", output: "",
            running: false, startedAt: nil, finishedAt: Date(),
            lastResult: ToolRunResult(outcome: .timedOut(5), stdout: "", stderr: ""),
            isInstalling: false, installSucceeded: nil, installOutput: nil, errorMessage: nil)
        XCTAssertEqual(timeout.statusText, "Timed out after 5 s")
    }

    func testStopCancelsRunAndRecordsCancelledState() async {
        let runner = SlowCancellingRunner()
        let model = ToolConsoleModel(
            toolID: "custom", catalog: fakeCatalog(), locate: { _ in "/fake/custom" },
            runner: { executable, arguments, timeout in
                await runner.run(executable, arguments, timeout)
            })
        model.run()
        await waitUntil { model.running }
        model.stop()
        await waitUntil { !model.running }
        XCTAssertEqual(model.lastResult?.outcome, .cancelled)
        XCTAssertTrue(model.output.contains("partial"))
        XCTAssertTrue(model.output.contains("cancelled"))
        let calls = await runner.calls
        XCTAssertEqual(calls, 1)
    }

    func testSaveFailureKeepsOutputAndReportsError() async throws {
        let result = ToolRunResult(
            outcome: .completed(exitCode: 0), stdout: "visible output", stderr: "")
        let fake = FakeRunner(result: result)
        let model = ToolConsoleModel(
            toolID: "wdutil", catalog: fakeCatalog(), locate: { _ in "/fake/wdutil" },
            runner: { executable, arguments, timeout in
                await fake.run(executable, arguments, timeout)
            })
        model.run()
        await waitUntil { !model.running }
        XCTAssertEqual(model.output, "visible output")

        let good = FileManager.default.temporaryDirectory
            .appendingPathComponent("e13-output-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: good) }
        XCTAssertNil(model.saveOutput(to: good))
        XCTAssertEqual(try String(contentsOf: good, encoding: .utf8), "visible output")
        XCTAssertNil(model.errorMessage)

        let bad = URL(fileURLWithPath: "/dev/null/lanfi-not-a-directory/out.txt")
        let error = model.saveOutput(to: bad)
        XCTAssertNotNil(error)
        XCTAssertEqual(model.errorMessage, error)
        XCTAssertTrue(error?.contains("Could not save output") ?? false)
        XCTAssertEqual(model.output, "visible output")
    }

    func testStoreKeepsDraftOutputAndRunningModelPerTool() async {
        let result = ToolRunResult(outcome: .completed(exitCode: 0), stdout: "kept", stderr: "")
        let fake = FakeRunner(result: result, hold: true)
        let first = ToolConsoleModel(
            toolID: "wdutil", catalog: fakeCatalog(), locate: { _ in "/fake/wdutil" },
            runner: { executable, arguments, timeout in
                await fake.run(executable, arguments, timeout)
            })
        first.arguments = "draft"
        first.run()
        XCTAssertTrue(first.running)
        for _ in 0..<100 {
            if await fake.calls == 1 { break }
            await Task.yield()
        }
        let other = ToolConsoleModel(
            toolID: "blueutil", catalog: fakeCatalog(), locate: { _ in "/fake/blueutil" })
        XCTAssertFalse(other.running)
        await fake.finish()
        await waitUntil { !first.running }
        XCTAssertEqual(first.output, "kept")
        XCTAssertEqual(first.arguments, "draft")
        XCTAssertTrue(ToolConsoleStore.shared.model(for: "wdutil") === ToolConsoleStore.shared.model(for: "wdutil"))
    }
}
