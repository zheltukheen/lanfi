import Foundation

public enum Iperf3Direction: String, CaseIterable, Identifiable, Sendable, Codable {
    case upload
    case download
    case bidirectional

    public var id: String { rawValue }

    public var argument: String? {
        switch self {
        case .upload: return nil
        case .download: return "-R"
        case .bidirectional: return "--bidir"
        }
    }
}

public struct Iperf3Interval: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let start: Double
    public let end: Double
    public let megabitsPerSecond: Double

    public init(
        id: UUID = UUID(),
        start: Double,
        end: Double,
        megabitsPerSecond: Double
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.megabitsPerSecond = megabitsPerSecond
    }
}

public struct Iperf3Report: Equatable, Sendable {
    public let host: String
    public let port: UInt16
    public let direction: Iperf3Direction
    public let sentMegabitsPerSecond: Double?
    public let receivedMegabitsPerSecond: Double?
    public let summaryMegabitsPerSecond: Double?
    public let intervals: [Iperf3Interval]
    public let durationSeconds: Double?
    public let testedAt: Date

    public init(
        host: String, port: UInt16, direction: Iperf3Direction,
        sentMegabitsPerSecond: Double?, receivedMegabitsPerSecond: Double?,
        summaryMegabitsPerSecond: Double?, intervals: [Iperf3Interval], durationSeconds: Double?,
        testedAt: Date
    ) {
        self.host = host
        self.port = port
        self.direction = direction
        self.sentMegabitsPerSecond = sentMegabitsPerSecond
        self.receivedMegabitsPerSecond = receivedMegabitsPerSecond
        self.summaryMegabitsPerSecond = summaryMegabitsPerSecond
        self.intervals = intervals
        self.durationSeconds = durationSeconds
        self.testedAt = testedAt
    }

    public var headlineMegabitsPerSecond: Double? {
        switch direction {
        case .upload: return sentMegabitsPerSecond ?? summaryMegabitsPerSecond
        case .download: return receivedMegabitsPerSecond ?? summaryMegabitsPerSecond
        case .bidirectional: return summaryMegabitsPerSecond ?? sentMegabitsPerSecond
        }
    }

    /// One point per interval for the VoiceOver audio graph: the interval
    /// end time on x, its measured rate on y. Intervals are already in
    /// time order from the parser, so the pitch follows the test.
    public var accessibilityPoints: [(seconds: Double, mbps: Double)] {
        intervals.map { (seconds: $0.end, mbps: $0.megabitsPerSecond) }
    }
}

public enum Iperf3Parser {
    public static func parse(
        _ data: Data,
        host: String,
        port: UInt16,
        direction: Iperf3Direction
    ) throws -> Iperf3Report {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else {
            throw Iperf3Error.invalidOutput
        }
        let intervals = (object["intervals"] as? [[String: Any]] ?? []).compactMap {
            interval -> Iperf3Interval? in
            guard let sum = interval["sum"] as? [String: Any],
                let bits = number(sum["bits_per_second"])
            else { return nil }
            return Iperf3Interval(
                start: number(sum["start"]) ?? 0,
                end: number(sum["end"]) ?? 0,
                megabitsPerSecond: bits / 1_000_000
            )
        }
        let end = object["end"] as? [String: Any]
        let sent = (end?["sum_sent"] as? [String: Any]).flatMap {
            number($0["bits_per_second"])
        }.map { $0 / 1_000_000 }
        let received = (end?["sum_received"] as? [String: Any]).flatMap {
            number($0["bits_per_second"])
        }.map { $0 / 1_000_000 }
        let summary = (end?["sum"] as? [String: Any]).flatMap {
            number($0["bits_per_second"])
        }.map { $0 / 1_000_000 }

        return Iperf3Report(
            host: host,
            port: port,
            direction: direction,
            sentMegabitsPerSecond: sent,
            receivedMegabitsPerSecond: received,
            summaryMegabitsPerSecond: summary,
            intervals: intervals,
            durationSeconds: intervals.last?.end,
            testedAt: Date()
        )
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }
}

public enum Iperf3Error: Error, Equatable, LocalizedError {
    case notInstalled
    case invalidOutput
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "iperf3 is not installed. Install it with: brew install iperf3"
        case .invalidOutput:
            return "iperf3 returned data that could not be parsed."
        case .failed(let message):
            return message.isEmpty ? "iperf3 failed." : message
        }
    }
}
