import Foundation
import LanFiCore

enum ProcessTrafficService {
    static let toolPath = "/usr/bin/nettop"

    /// Two overlapping snapshots one second apart. Each `nettop -l 1` call
    /// reports a five-second window, so running them concurrently keeps the
    /// pair to roughly six seconds instead of ten.
    static func sample(interval: TimeInterval = 1) async throws -> [ProcessTrafficDelta] {
        let firstTask = Task { try await snapshot() }
        try await Task.sleep(nanoseconds: UInt64(max(0.2, interval) * 1_000_000_000))
        let secondTask = Task { try await snapshot() }
        let first = try await firstTask.value
        let second = try await secondTask.value
        return ProcessTrafficParser.deltas(
            previous: first, current: second, interval: interval)
    }

    static func snapshot() async throws -> [ProcessTrafficRow] {
        try await Task.detached(priority: .userInitiated) {
            try readSnapshot()
        }.value
    }

    private static func readSnapshot() throws -> [ProcessTrafficRow] {
        let result = try ChildProcessIO.run(
            toolPath, ["-P", "-x", "-l", "1", "-J", "bytes_in,bytes_out"])
        guard result.status == 0 else {
            throw NSError(
                domain: "LanFi.ProcessTraffic", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "nettop exited with an error."])
        }
        return ProcessTrafficParser.parse(result.text)
    }
}

enum ProcessTrafficFormat {
    static func rate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "0 B/s" }
        let units = ["B/s", "KB/s", "MB/s", "GB/s"]
        var value = bytesPerSecond
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        return String(format: value >= 100 ? "%.0f %@" : "%.1f %@", value, units[unit])
    }

    static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }
}
