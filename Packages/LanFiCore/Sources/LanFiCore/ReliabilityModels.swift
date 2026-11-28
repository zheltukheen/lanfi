import Foundation

/// An event that can cost the link reliability. The app maps its monitor
/// events onto this smaller vocabulary so the score is computed in the package
/// and can be tested without the monitor.
public enum ReliabilitySignal: String, CaseIterable, Codable, Sendable {
    case disconnected
    case roamingFailure
    case weakSignal
    case deauthBurst
    case securityChanged
    case channelChanged
    case gatewayChanged
    case dnsMismatch
    case vpnDropped
    case vpnLeak
}

public struct ReliabilitySignalRecord: Equatable, Sendable {
    public let signal: ReliabilitySignal
    public let at: Date

    public init(signal: ReliabilitySignal, at: Date) {
        self.signal = signal
        self.at = at
    }
}

public struct ReliabilitySample: Equatable, Sendable {
    public let at: Date
    public let rssi: Int

    public init(at: Date, rssi: Int) {
        self.at = at
        self.rssi = rssi
    }
}

public enum ReliabilityGrade: String, Equatable, Sendable {
    /// Too little history to judge either way; not the same as "bad".
    case insufficient
    case good
    case fair
    case poor
}

/// One repeated problem with the time range it happened in.
public struct ReliabilityProblem: Equatable, Identifiable, Sendable {
    public let signal: ReliabilitySignal
    public let count: Int
    public let firstAt: Date
    public let lastAt: Date

    public init(signal: ReliabilitySignal, count: Int, firstAt: Date, lastAt: Date) {
        self.signal = signal
        self.count = count
        self.firstAt = firstAt
        self.lastAt = lastAt
    }

    public var id: String { signal.rawValue }
}

/// A stretch of the window with no samples: LanFi was closed, the Mac slept,
/// or the monitor stopped recording. Kept apart from the score so a quiet
/// period is reported as *unobserved* rather than counted as a healthy one.
public struct ReliabilityObservationGap: Equatable, Identifiable, Sendable {
    public let start: Date
    public let end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }

    public var id: TimeInterval { start.timeIntervalSince1970 }
    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

public struct ReliabilityAssessment: Equatable, Sendable {
    /// Nil when the history is too sparse to score.
    public let score: Int?
    public let grade: ReliabilityGrade
    public let sampleCount: Int
    public let observedSeconds: TimeInterval
    public let averageRSSI: Int?
    public let weakSampleShare: Double
    public let problems: [ReliabilityProblem]
    public let startedAt: Date?
    public let endedAt: Date?
    /// Periods inside the window that have no samples at all.
    public let gaps: [ReliabilityObservationGap]
    /// Seconds of the window no sample covers.
    public let unobservedSeconds: TimeInterval
    /// Share of the window that was actually observed, 0…1.
    public let coverage: Double

    public init(
        score: Int?, grade: ReliabilityGrade, sampleCount: Int, observedSeconds: TimeInterval,
        averageRSSI: Int?, weakSampleShare: Double, problems: [ReliabilityProblem],
        startedAt: Date?, endedAt: Date?, gaps: [ReliabilityObservationGap] = [],
        unobservedSeconds: TimeInterval = 0, coverage: Double = 1
    ) {
        self.score = score
        self.grade = grade
        self.sampleCount = sampleCount
        self.observedSeconds = observedSeconds
        self.averageRSSI = averageRSSI
        self.weakSampleShare = weakSampleShare
        self.problems = problems
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.gaps = gaps
        self.unobservedSeconds = unobservedSeconds
        self.coverage = coverage
    }

    public static let empty = ReliabilityAssessment(
        score: nil, grade: .insufficient, sampleCount: 0, observedSeconds: 0, averageRSSI: nil,
        weakSampleShare: 0, problems: [], startedAt: nil, endedAt: nil, gaps: [],
        unobservedSeconds: 0, coverage: 1)

    public var isInsufficient: Bool { grade == .insufficient }
}

/// Scores the last stretch of the monitor history.
///
/// The score starts at 100 and loses points for disconnects, failed roams,
/// deauth bursts, security/gateway/DNS/VPN events, channel changes and time
/// spent at a weak signal. Every category is capped, so one storm cannot drive
/// the score to zero on its own, and the thresholds for "not enough data" are
/// explicit rather than a low score in disguise.
public enum ReliabilityAssessor {
    /// Ten samples and five minutes: below this a verdict would describe the
    /// sampling rate, not the network.
    public static let minimumSamples = 10
    public static let minimumObservation: TimeInterval = 5 * 60
    /// A window this empty cannot describe the network, however many samples
    /// it started with.
    public static let minimumCoverage = 0.5
    /// Shortest silence treated as a gap; below it, a sparse sample interval is
    /// just a sparse sample interval.
    public static let minimumGap: TimeInterval = 120

    public static func assess(
        samples: [ReliabilitySample], signals: [ReliabilitySignalRecord]
    ) -> ReliabilityAssessment {
        let ordered = samples.sorted { $0.at < $1.at }
        guard let first = ordered.first, let last = ordered.last else {
            return .empty
        }
        let observed = last.at.timeIntervalSince(first.at)
        let average = Int(
            (Double(ordered.reduce(0) { $0 + $1.rssi }) / Double(ordered.count)).rounded())
        let weak = ordered.filter { $0.rssi <= -75 }.count
        let weakShare = Double(weak) / Double(ordered.count)
        let problems = problemList(signals)
        let gaps = observationGaps(ordered)
        let unobserved = gaps.reduce(0) { $0 + $1.duration }
        let coverage = observed > 0 ? min(1, max(0, 1 - unobserved / observed)) : 0
        let enough =
            ordered.count >= minimumSamples && observed >= minimumObservation
            && coverage >= minimumCoverage

        guard enough else {
            return ReliabilityAssessment(
                score: nil, grade: .insufficient, sampleCount: ordered.count,
                observedSeconds: observed, averageRSSI: average, weakSampleShare: weakShare,
                problems: problems, startedAt: first.at, endedAt: last.at, gaps: gaps,
                unobservedSeconds: unobserved, coverage: coverage)
        }

        var score = 100
        for problem in problems {
            let weight = weights(for: problem.signal)
            score -= min(problem.count * weight.each, weight.cap)
        }
        score -= min(25, Int((weakShare * 25).rounded()))
        score = max(0, min(100, score))

        let grade: ReliabilityGrade
        switch score {
        case 85...: grade = .good
        case 60..<85: grade = .fair
        default: grade = .poor
        }

        return ReliabilityAssessment(
            score: score, grade: grade, sampleCount: ordered.count, observedSeconds: observed,
            averageRSSI: average, weakSampleShare: weakShare, problems: problems,
            startedAt: first.at, endedAt: last.at, gaps: gaps, unobservedSeconds: unobserved,
            coverage: coverage)
    }

    /// Silences longer than both a floor and five times the usual sample
    /// interval. A closed app or a sleeping Mac leaves one long silence;
    /// jittered scheduling does not.
    static func observationGaps(_ ordered: [ReliabilitySample]) -> [ReliabilityObservationGap] {
        guard ordered.count >= 2 else { return [] }
        let intervals = zip(ordered.dropFirst(), ordered)
            .map { $0.at.timeIntervalSince($1.at) }
            .filter { $0 > 0 }
            .sorted()
        let median = intervals.isEmpty ? 30 : intervals[intervals.count / 2]
        let threshold = max(minimumGap, median * 5)
        return zip(ordered, ordered.dropFirst()).compactMap { previous, next in
            guard next.at.timeIntervalSince(previous.at) > threshold else { return nil }
            return ReliabilityObservationGap(start: previous.at, end: next.at)
        }
    }

    /// One row per signal, ordered by how much it can cost the score.
    static func problemList(_ signals: [ReliabilitySignalRecord]) -> [ReliabilityProblem] {
        var grouped: [ReliabilitySignal: [Date]] = [:]
        for record in signals {
            grouped[record.signal, default: []].append(record.at)
        }
        return grouped.compactMap { signal, dates -> ReliabilityProblem? in
            guard let first = dates.min(), let last = dates.max() else { return nil }
            return ReliabilityProblem(
                signal: signal, count: dates.count, firstAt: first, lastAt: last)
        }.sorted { lhs, rhs in
            let left = weights(for: lhs.signal)
            let right = weights(for: rhs.signal)
            let leftCost = min(lhs.count * left.each, left.cap)
            let rightCost = min(rhs.count * right.each, right.cap)
            if leftCost != rightCost { return leftCost > rightCost }
            return lhs.signal.rawValue < rhs.signal.rawValue
        }
    }

    static func weights(for signal: ReliabilitySignal) -> (each: Int, cap: Int) {
        switch signal {
        case .disconnected: return (12, 40)
        case .roamingFailure: return (10, 30)
        case .gatewayChanged: return (8, 16)
        case .deauthBurst: return (6, 18)
        case .vpnDropped: return (6, 12)
        case .securityChanged: return (5, 15)
        case .vpnLeak: return (5, 15)
        case .dnsMismatch: return (4, 12)
        case .weakSignal: return (3, 12)
        case .channelChanged: return (1, 5)
        }
    }
}
