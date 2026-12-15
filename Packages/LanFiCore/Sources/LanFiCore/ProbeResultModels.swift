import Foundation

public enum PingTransport: String, CaseIterable, Identifiable, Sendable {
    case icmp
    case tcp

    public var id: String { rawValue }
    public var title: String { self == .icmp ? "ICMP" : "TCP" }
}

public struct PingSample: Identifiable, Equatable, Sendable {
    public let sequence: Int
    public let rttMilliseconds: Double?
    public let at: Date
    public let error: String?

    public var id: Int { sequence }
    public var succeeded: Bool { rttMilliseconds != nil }

    public init(sequence: Int, rttMilliseconds: Double?, at: Date = Date(), error: String? = nil) {
        self.sequence = sequence
        self.rttMilliseconds = rttMilliseconds
        self.at = at
        self.error = error
    }
}

public struct PingStatistics: Equatable, Sendable {
    public let host: String
    public let samples: [PingSample]

    public init(host: String, samples: [PingSample]) {
        self.host = host
        self.samples = samples
    }

    public var transmitted: Int { samples.count }
    public var received: Int { samples.filter(\.succeeded).count }

    public var packetLossPercent: Double {
        guard transmitted > 0 else { return 0 }
        return Double(transmitted - received) / Double(transmitted) * 100
    }

    public var rttValues: [Double] { samples.compactMap(\.rttMilliseconds) }

    /// The points the round-trip chart draws, in probe order with lost probes
    /// left out. The chart's VoiceOver descriptor reads the same list, so a
    /// timed-out probe is silent in the audio graph instead of reading as
    /// zero milliseconds.
    public var roundTripAccessibilityPoints: [(sequence: Int, rttMilliseconds: Double)] {
        samples.compactMap { sample in
            guard let rtt = sample.rttMilliseconds else { return nil }
            return (sequence: sample.sequence, rttMilliseconds: rtt)
        }
    }

    public var minMilliseconds: Double? { rttValues.min() }
    public var maxMilliseconds: Double? { rttValues.max() }

    public var averageMilliseconds: Double? {
        guard !rttValues.isEmpty else { return nil }
        return rttValues.reduce(0, +) / Double(rttValues.count)
    }

    public var standardDeviationMilliseconds: Double? {
        guard rttValues.count > 1, let average = averageMilliseconds else { return nil }
        let variance = rttValues.reduce(0) { $0 + pow($1 - average, 2) } / Double(rttValues.count)
        return sqrt(variance)
    }

    /// Mean absolute difference between consecutive replies — the jitter figure
    /// Netutilus shows next to loss.
    public var jitterMilliseconds: Double? {
        guard rttValues.count > 1 else { return nil }
        var total = 0.0
        for index in 1..<rttValues.count {
            total += abs(rttValues[index] - rttValues[index - 1])
        }
        return total / Double(rttValues.count - 1)
    }
}

public struct TracerouteHop: Identifiable, Equatable, Sendable {
    public let ttl: Int
    public let address: String?
    public let hostname: String?
    public let milliseconds: [Double]
    public let timedOut: Bool

    public var id: Int { ttl }

    public var averageMilliseconds: Double? {
        guard !milliseconds.isEmpty else { return nil }
        return milliseconds.reduce(0, +) / Double(milliseconds.count)
    }

    public init(
        ttl: Int,
        address: String?,
        hostname: String? = nil,
        milliseconds: [Double] = [],
        timedOut: Bool = false
    ) {
        self.ttl = ttl
        self.address = address
        self.hostname = hostname
        self.milliseconds = milliseconds
        self.timedOut = timedOut
    }
}

public struct TracerouteReport: Equatable, Sendable {
    public let host: String
    public let hops: [TracerouteHop]
    public let startedAt: Date

    public init(host: String, hops: [TracerouteHop], startedAt: Date) {
        self.host = host
        self.hops = hops
        self.startedAt = startedAt
    }

    public var reachedTarget: Bool { hops.last?.address != nil }
}

public struct DNSResult: Equatable, Sendable {
    public let host: String
    public let addresses: [String]
    public let milliseconds: Int

    public init(host: String, addresses: [String], milliseconds: Int) {
        self.host = host
        self.addresses = addresses
        self.milliseconds = milliseconds
    }
}

public struct HTTPResult: Equatable, Sendable {
    public let statusCode: Int
    public let finalURL: URL?
    public let bodyPrefix: String
    public let milliseconds: Int

    public init(statusCode: Int, finalURL: URL?, bodyPrefix: String, milliseconds: Int) {
        self.statusCode = statusCode
        self.finalURL = finalURL
        self.bodyPrefix = bodyPrefix
        self.milliseconds = milliseconds
    }
}
