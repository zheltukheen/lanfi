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
    static func text(_ executable: String, _ arguments: [String]) -> String? {
        guard let result = try? run(executable, arguments) else { return nil }
        return result.text
    }
}
