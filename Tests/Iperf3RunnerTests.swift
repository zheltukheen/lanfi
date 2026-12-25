import LanFiCore
import XCTest

final class Iperf3RunnerTests: XCTestCase {
    func testCancellationTerminatesChildProcess() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("iperf3-runner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("fake-iperf3.sh")
        let pidFile = directory.appendingPathComponent("pid")
        let scriptText = """
            #!/bin/sh
            echo $$ > '\(pidFile.path)'
            exec sleep 30
            """
        try scriptText.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: script.path)

        let runner = Iperf3Runner(executableURL: script)
        let task = Task {
            try await runner.run(
                host: "example.test", port: 5201, durationSeconds: 30, direction: .upload)
        }

        var pid: Int32?
        for _ in 0..<100 {
            if let text = try? String(contentsOf: pidFile, encoding: .utf8),
                let value = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines))
            {
                pid = value
                break
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        let childPID = try XCTUnwrap(pid)
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // Expected.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        var alive = true
        for _ in 0..<60 {
            if kill(childPID, 0) != 0 {
                alive = false
                break
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertFalse(alive, "iperf3 child process survived cancellation")
    }

    func testMissingExecutableReportsNotInstalled() async {
        let runner = Iperf3Runner(
            executableURL: URL(fileURLWithPath: "/nonexistent/iperf3-\(UUID().uuidString)"))
        do {
            _ = try await runner.run(
                host: "example.test", port: 5201, durationSeconds: 1, direction: .upload)
            XCTFail("Expected notInstalled or failed launch")
        } catch let error as Iperf3Error {
            switch error {
            case .notInstalled, .failed:
                break
            default:
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
