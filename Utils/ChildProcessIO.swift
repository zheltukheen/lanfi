import Foundation

/// The one way LanFi runs a short read-only child (`lsof`, `nettop`, `scutil`,
/// `system_profiler`) and collects what it printed.
///
/// Eight services hand-rolled `Process` + `Pipe` + read, and several called
/// `waitUntilExit()` before reading: once the child fills the pipe it blocks on
/// write while the parent waits for it to exit, so the call hangs. Reading the
/// pipe first removes that deadlock, and stderr handling is now the same
/// everywhere.
enum ChildProcessIO {
    struct Result: Sendable {
        let status: Int32
        let stdout: Data

        var text: String { String(decoding: stdout, as: UTF8.self) }
    }

    /// Synchronous, so call it from the detached task the caller already uses.
    @discardableResult
    static func run(_ executable: String, _ arguments: [String]) throws -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Result(status: process.terminationStatus, stdout: data)
    }

    /// Text for a caller that only wants a successful answer, nil otherwise.
    /// A non-zero status is a failure even when the child printed something:
    /// half an error message is not an answer.
    static func text(_ executable: String, _ arguments: [String]) -> String? {
        guard let result = try? run(executable, arguments), result.status == 0 else { return nil }
        return result.text
    }

    /// The same run, keeping what the child wrote to stderr so a failure can be
    /// reported to the user.
    struct ResultWithError: Sendable {
        let status: Int32
        let stdout: Data
        let stderr: Data

        var text: String { String(decoding: stdout, as: UTF8.self) }
        var errorText: String {
            String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Stderr goes to a temporary file rather than a second pipe: a pipe fills
    /// at 64 KB, and a child that hits that limit while we are still draining
    /// stdout never exits — the parent waits for an exit that cannot happen.
    static func runCapturingError(_ executable: String, _ arguments: [String]) throws
        -> ResultWithError
    {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let stdout = Pipe()
        let errorURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-stderr-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        let errorHandle = try FileHandle(forWritingTo: errorURL)
        process.standardOutput = stdout
        process.standardError = errorHandle
        defer { try? FileManager.default.removeItem(at: errorURL) }
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try? errorHandle.close()
        let errorData = (try? Data(contentsOf: errorURL)) ?? Data()
        return ResultWithError(
            status: process.terminationStatus, stdout: data, stderr: errorData)
    }
}
