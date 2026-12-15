import Foundation

/// One per-process row from `nettop -P -x -l 1 -J bytes_in,bytes_out`.
public struct ProcessTrafficRow: Identifiable, Equatable, Sendable {
    public let process: String
    public let pid: Int
    public let bytesIn: UInt64
    public let bytesOut: UInt64

    public init(process: String, pid: Int, bytesIn: UInt64, bytesOut: UInt64) {
        self.process = process
        self.pid = pid
        self.bytesIn = bytesIn
        self.bytesOut = bytesOut
    }

    public var id: String { "\(process)|\(pid)" }
    public var totalBytes: UInt64 { bytesIn + bytesOut }
}

/// Bytes transferred between two nettop samples, with per-second rates.
public struct ProcessTrafficDelta: Identifiable, Equatable, Sendable {
    public let process: String
    public let pid: Int
    public let receivedBytes: UInt64
    public let sentBytes: UInt64
    public let receivedBytesPerSecond: Double
    public let sentBytesPerSecond: Double

    public init(
        process: String, pid: Int, receivedBytes: UInt64, sentBytes: UInt64,
        receivedBytesPerSecond: Double, sentBytesPerSecond: Double
    ) {
        self.process = process
        self.pid = pid
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
        self.receivedBytesPerSecond = receivedBytesPerSecond
        self.sentBytesPerSecond = sentBytesPerSecond
    }

    public var id: String { "\(process)|\(pid)" }
    public var totalBytes: UInt64 { receivedBytes + sentBytes }
    public var totalBytesPerSecond: Double { receivedBytesPerSecond + sentBytesPerSecond }
}

public enum ProcessTrafficParser {
    /// Parses the `-J bytes_in,bytes_out` layout. Process names can contain
    /// spaces, so the two counters are read from the end of the line.
    public static func parse(_ output: String) -> [ProcessTrafficRow] {
        var rows: [ProcessTrafficRow] = []
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("bytes_in") else { continue }
            let parts = trimmed.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 3,
                let bytesIn = UInt64(parts[parts.count - 2]),
                let bytesOut = UInt64(parts[parts.count - 1])
            else { continue }

            let nameAndPID = parts.dropLast(2).joined(separator: " ")
            guard let dot = nameAndPID.lastIndex(of: "."),
                let pid = Int(nameAndPID[nameAndPID.index(after: dot)...])
            else { continue }
            let process = String(nameAndPID[..<dot])
            guard !process.isEmpty else { continue }
            rows.append(
                ProcessTrafficRow(
                    process: process, pid: pid, bytesIn: bytesIn, bytesOut: bytesOut))
        }
        return rows.sorted { lhs, rhs in
            if lhs.totalBytes != rhs.totalBytes { return lhs.totalBytes > rhs.totalBytes }
            return lhs.process.localizedStandardCompare(rhs.process) == .orderedAscending
        }
    }

    /// Joins two cumulative snapshots. Counters can reset when a process
    /// restarts, so negative deltas are clamped to zero.
    public static func deltas(
        previous: [ProcessTrafficRow],
        current: [ProcessTrafficRow],
        interval: TimeInterval
    ) -> [ProcessTrafficDelta] {
        let seconds = max(0.1, interval)
        let before = Dictionary(
            previous.map { ("\($0.process)|\($0.pid)", $0) },
            uniquingKeysWith: { first, _ in first })
        let result = current.map { row -> ProcessTrafficDelta in
            let old = before[row.id]
            let received = row.bytesIn >= (old?.bytesIn ?? 0) ? row.bytesIn - (old?.bytesIn ?? 0) : 0
            let sent = row.bytesOut >= (old?.bytesOut ?? 0) ? row.bytesOut - (old?.bytesOut ?? 0) : 0
            return ProcessTrafficDelta(
                process: row.process,
                pid: row.pid,
                receivedBytes: received,
                sentBytes: sent,
                receivedBytesPerSecond: Double(received) / seconds,
                sentBytesPerSecond: Double(sent) / seconds)
        }
        return result.sorted { lhs, rhs in
            if lhs.totalBytes != rhs.totalBytes { return lhs.totalBytes > rhs.totalBytes }
            return lhs.process.localizedStandardCompare(rhs.process) == .orderedAscending
        }
    }
}

public enum ProcessTrafficFormat {
    public static func rate(_ bytesPerSecond: Double) -> String {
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

    public static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }
}
