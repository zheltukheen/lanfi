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

struct Iperf3Runner {
    static let candidates = [
        "/opt/homebrew/bin/iperf3",
        "/usr/local/bin/iperf3",
        "/usr/bin/iperf3",
    ]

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
        try await Task.detached(priority: .utility) {
            guard let executable = Self.locate() else { throw Iperf3Error.notInstalled }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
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

            let deadline = Date().addingTimeInterval(Double(durationSeconds) + 15)
            while process.isRunning && Date() < deadline {
                do {
                    try await Task.sleep(nanoseconds: 100_000_000)
                } catch {
                    process.terminate()
                    throw error
                }
            }
            if process.isRunning {
                process.terminate()
                throw Iperf3Error.failed("iperf3 did not finish in time.")
            }

            let data = await stdoutTask.value
            let errorText = String(decoding: await stderrTask.value, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard process.terminationStatus == 0 else {
                throw Iperf3Error.failed(
                    errorText.isEmpty ? "iperf3 exited with \(process.terminationStatus)." : errorText)
            }
            return try Iperf3Parser.parse(
                data, host: host, port: port, direction: direction)
        }.value
    }
}
