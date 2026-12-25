import Darwin
import Foundation
import LanFiCore

extension Iperf3Direction {
    var title: String {
        switch self {
        case .upload: return String(localized: "Upload")
        case .download: return String(localized: "Download")
        case .bidirectional: return String(localized: "Bidirectional")
        }
    }
}

protocol Iperf3Running: Sendable {
    func run(
        host: String,
        port: UInt16,
        durationSeconds: Int,
        direction: Iperf3Direction
    ) async throws -> Iperf3Report
}

struct Iperf3Runner: Iperf3Running {
    static let candidates = [
        "/opt/homebrew/bin/iperf3",
        "/usr/local/bin/iperf3",
        "/usr/bin/iperf3",
    ]

    let executableURL: URL?

    init(executableURL: URL? = nil) {
        self.executableURL = executableURL
    }

    static func locate() -> String? {
        candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func arguments(
        host: String,
        port: UInt16,
        durationSeconds: Int,
        direction: Iperf3Direction
    ) -> [String] {
        var arguments = [
            "-c", host,
            "-p", String(port),
            "-t", String(max(1, min(durationSeconds, 120))),
            "-J",
        ]
        if let extra = direction.argument { arguments.append(extra) }
        return arguments
    }

    func run(
        host: String,
        port: UInt16,
        durationSeconds: Int,
        direction: Iperf3Direction
    ) async throws -> Iperf3Report {
        let executable =
            executableURL ?? Self.locate().map { URL(fileURLWithPath: $0) }
        guard let executable else { throw Iperf3Error.notInstalled }
        let process = Process()
        process.executableURL = executable
        process.arguments = Self.arguments(
            host: host, port: port, durationSeconds: durationSeconds, direction: direction)
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        do {
            try process.run()
        } catch {
            throw Iperf3Error.failed(error.localizedDescription)
        }

        // Drain both pipes while iperf3 runs. Waiting for the process to
        // exit before reading deadlocks as soon as the JSON report fills
        // the 64 KB pipe buffer, which it does for a normal test.
        let stdoutHandle = output.fileHandleForReading
        let stderrHandle = errors.fileHandleForReading
        let stdoutTask = Task.detached { stdoutHandle.readDataToEndOfFile() }
        let stderrTask = Task.detached { stderrHandle.readDataToEndOfFile() }
        let terminator = ProcessTerminator(process: process)

        let deadline = Date().addingTimeInterval(Double(durationSeconds) + 15)
        do {
            try await withTaskCancellationHandler {
                while process.isRunning && Date() < deadline {
                    try await Task.sleep(nanoseconds: 100_000_000)
                    try Task.checkCancellation()
                }
            } onCancel: {
                terminator.terminate()
            }
        } catch {
            terminator.terminateAndWait()
            _ = await stdoutTask.value
            _ = await stderrTask.value
            throw error
        }
        if process.isRunning {
            terminator.terminateAndWait()
            _ = await stdoutTask.value
            _ = await stderrTask.value
            throw Iperf3Error.failed("iperf3 did not finish in time.")
        }

        let data = await stdoutTask.value
        let errorText = String(decoding: await stderrTask.value, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw Iperf3Error.failed(
                errorText.isEmpty ? "iperf3 exited with \(process.terminationStatus)." : errorText)
        }
        return try Iperf3Parser.parse(
            data, host: host, port: port, direction: direction)
    }
}

/// Stops an iperf3 child with SIGTERM, waits briefly, then escalates to
/// SIGKILL so a cancelled or timed-out run cannot leave a live process.
private final class ProcessTerminator: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var terminated = false

    init(process: Process) {
        self.process = process
    }

    func terminate() {
        lock.lock()
        if terminated {
            lock.unlock()
            return
        }
        terminated = true
        lock.unlock()
        guard process.isRunning else { return }
        process.terminate()
        let pid = process.processIdentifier
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [process] in
            if process.isRunning { kill(pid, SIGKILL) }
        }
    }

    func terminateAndWait() {
        terminate()
        let deadline = Date().addingTimeInterval(3)
        while process.isRunning && Date() < deadline {
            usleep(50_000)
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
    }
}
