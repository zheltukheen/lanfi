import Foundation

import Foundation

/// A resolver the benchmark measures. The system resolver has no address: the
/// client reads whatever the Mac is using right now.
public struct DNSBenchmarkResolver: Identifiable, Equatable, Sendable {
    public init(id: String, name: String, resolver: DNSResolver) {
        self.id = id
        self.name = name
        self.resolver = resolver
    }

    public let id: String
    public let name: String
    public let resolver: DNSResolver

    public static let system = DNSBenchmarkResolver(
        id: "system", name: "System", resolver: .system)
    public static let cloudflare = DNSBenchmarkResolver(
        id: "cloudflare", name: "Cloudflare 1.1.1.1", resolver: .cloudflare)
    public static let google = DNSBenchmarkResolver(
        id: "google", name: "Google 8.8.8.8", resolver: .google)
    public static let quad9 = DNSBenchmarkResolver(
        id: "quad9", name: "Quad9 9.9.9.9",
        resolver: DNSResolver(id: "quad9", name: "Quad9", address: "9.9.9.9"))

    /// Never a preset for switching — this list only drives the measurement.
    public static let defaults: [DNSBenchmarkResolver] = [.system, .cloudflare, .google, .quad9]
}

/// One row of the benchmark table.
public struct DNSBenchmarkResult: Identifiable, Equatable, Sendable {
    public init(resolverID: String, name: String, samples: [Double], failures: Int) {
        self.resolverID = resolverID
        self.name = name
        self.samples = samples
        self.failures = failures
    }

    public let resolverID: String
    public let name: String
    public let samples: [Double]
    public let failures: Int

    public var id: String { resolverID }

    public var medianMilliseconds: Double? {
        DNSBenchmarkRanker.median(samples)
    }

    public var fastestMilliseconds: Double? { samples.min() }
    public var slowestMilliseconds: Double? { samples.max() }
    public var lookupCount: Int { samples.count + failures }
}

public struct DNSBenchmarkReport: Equatable, Sendable {
    public init(startedAt: Date, results: [DNSBenchmarkResult]) {
        self.startedAt = startedAt
        self.results = results
    }

    public let startedAt: Date
    public let results: [DNSBenchmarkResult]

    public var ranked: [DNSBenchmarkResult] { DNSBenchmarkRanker.ranked(results) }

    /// The fastest resolver that answered everything, if there is one. The UI
    /// only ever recommends; it never switches the system resolver by itself.
    public var fastest: DNSBenchmarkResult? {
        ranked.first { $0.medianMilliseconds != nil && $0.failures == 0 }
    }
}

public enum DNSBenchmarkRanker {
    /// Median of the successful lookups. A median ignores the one slow outlier
    /// a resolver hits when its cache is cold.
    public static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    /// Answered resolvers first, fastest median first, then fewest failures.
    public static func ranked(_ results: [DNSBenchmarkResult]) -> [DNSBenchmarkResult] {
        results.sorted { lhs, rhs in
            switch (lhs.medianMilliseconds, rhs.medianMilliseconds) {
            case let (left?, right?):
                if left != right { return left < right }
            case (.some, nil):
                return true
            case (nil, .some):
                return false
            case (nil, nil):
                break
            }
            if lhs.failures != rhs.failures { return lhs.failures < rhs.failures }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}
