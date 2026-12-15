import Foundation

/// G37 — whether the current link suits a named workload.
///
/// PeakHour 6 ships an "Advisor" that answers the same question for video calls,
/// gaming and streaming. LanFi already measures the inputs (latency, jitter,
/// throughput); this type only judges them, so the verdict is testable and the
/// same numbers cannot be called "good" on one screen and "poor" on another.
public enum WorkloadProfile: String, CaseIterable, Identifiable, Sendable {
    case videoCall
    case gaming
    case streaming

    public var id: String { rawValue }
}

public enum WorkloadVerdict: String, Equatable, Sendable {
    case suits
    case marginal
    case poor
    /// A required input was never measured, so the app refuses to guess.
    case insufficient
}

public struct WorkloadInput: Equatable, Sendable {
    public var latencyMilliseconds: Double?
    public var jitterMilliseconds: Double?
    public var lossPercent: Double?
    public var downloadMbps: Double?

    public init(
        latencyMilliseconds: Double? = nil, jitterMilliseconds: Double? = nil,
        lossPercent: Double? = nil, downloadMbps: Double? = nil
    ) {
        self.latencyMilliseconds = latencyMilliseconds
        self.jitterMilliseconds = jitterMilliseconds
        self.lossPercent = lossPercent
        self.downloadMbps = downloadMbps
    }

    public static let empty = WorkloadInput()
}

public struct WorkloadResult: Equatable, Identifiable, Sendable {
    public let profile: WorkloadProfile
    public let verdict: WorkloadVerdict

    public init(profile: WorkloadProfile, verdict: WorkloadVerdict) {
        self.profile = profile
        self.verdict = verdict
    }

    public var id: String { profile.rawValue }
}

/// Thresholds live in one table so a change is a one-line edit and the test
/// pins every profile against the same numbers the UI shows.
public enum WorkloadAssessor {
    public struct Thresholds {
        public let goodLatency: Double
        public let marginalLatency: Double
        public let goodDownload: Double
        public let marginalDownload: Double
        public let goodJitter: Double?
        public let marginalJitter: Double?
        public let goodLoss: Double?
        public let marginalLoss: Double?

        public init(
            goodLatency: Double, marginalLatency: Double, goodDownload: Double,
            marginalDownload: Double, goodJitter: Double?, marginalJitter: Double?,
            goodLoss: Double?, marginalLoss: Double?
        ) {
            self.goodLatency = goodLatency
            self.marginalLatency = marginalLatency
            self.goodDownload = goodDownload
            self.marginalDownload = marginalDownload
            self.goodJitter = goodJitter
            self.marginalJitter = marginalJitter
            self.goodLoss = goodLoss
            self.marginalLoss = marginalLoss
        }
    }

    public static func thresholds(for profile: WorkloadProfile) -> Thresholds {
        switch profile {
        case .videoCall:
            return Thresholds(
                goodLatency: 150, marginalLatency: 300,
                goodDownload: 3, marginalDownload: 1.5,
                goodJitter: 30, marginalJitter: 60,
                goodLoss: 1, marginalLoss: 3)
        case .gaming:
            return Thresholds(
                goodLatency: 50, marginalLatency: 100,
                goodDownload: 10, marginalDownload: 5,
                goodJitter: 15, marginalJitter: 30,
                goodLoss: 0.5, marginalLoss: 2)
        case .streaming:
            return Thresholds(
                goodLatency: 200, marginalLatency: 400,
                goodDownload: 25, marginalDownload: 8,
                goodJitter: nil, marginalJitter: nil,
                goodLoss: 2, marginalLoss: 5)
        }
    }

    public static func assess(_ input: WorkloadInput) -> [WorkloadResult] {
        WorkloadProfile.allCases.map { profile in
            WorkloadResult(profile: profile, verdict: verdict(profile, input))
        }
    }

    public static func verdict(_ profile: WorkloadProfile, _ input: WorkloadInput) -> WorkloadVerdict {
        // Every profile needs a measured latency and downlink rate; without
        // either, a green badge would be an invented result.
        guard let latency = input.latencyMilliseconds, let download = input.downloadMbps else {
            return .insufficient
        }
        let limits = thresholds(for: profile)
        var levels: [Level] = [
            level(latency, good: limits.goodLatency, marginal: limits.marginalLatency, lowerIsBetter: true),
            level(
                download, good: limits.goodDownload, marginal: limits.marginalDownload,
                lowerIsBetter: false),
        ]
        if let jitter = input.jitterMilliseconds,
            let good = limits.goodJitter, let marginal = limits.marginalJitter
        {
            levels.append(level(jitter, good: good, marginal: marginal, lowerIsBetter: true))
        }
        if let loss = input.lossPercent,
            let good = limits.goodLoss, let marginal = limits.marginalLoss
        {
            levels.append(level(loss, good: good, marginal: marginal, lowerIsBetter: true))
        }

        if levels.contains(.poor) { return .poor }
        if levels.contains(.marginal) { return .marginal }
        return .suits
    }

    private enum Level {
        case good
        case marginal
        case poor
    }

    private static func level(
        _ value: Double, good: Double, marginal: Double, lowerIsBetter: Bool
    ) -> Level {
        if lowerIsBetter {
            if value <= good { return .good }
            return value <= marginal ? .marginal : .poor
        }
        if value >= good { return .good }
        return value >= marginal ? .marginal : .poor
    }
}
