import Foundation
import LanFiCore

/// One gateway round-trip measurement, tied to the link it was taken on.
///
/// The four identity fields are stored with the number instead of being looked
/// up later: a sample taken on a different network, gateway or interface is not
/// comparable, and re-attributing it after the fact is exactly the mistake the
/// reference exists to avoid.
struct GatewayLatencySample: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let at: Date
    let interface: String
    let ssid: String
    let bssid: String
    let gateway: String
    /// Average RTT of the echoes in this sample.
    let milliseconds: Double

    init(id: UUID = UUID(), at: Date, identity: GatewayLatencyIdentity, milliseconds: Double) {
        self.id = id
        self.at = at
        self.interface = identity.interface
        self.ssid = identity.ssid
        self.bssid = identity.bssid
        self.gateway = identity.gateway
        self.milliseconds = milliseconds
    }

    var identity: GatewayLatencyIdentity {
        GatewayLatencyIdentity(
            interface: interface, ssid: ssid, bssid: bssid, gateway: gateway)
    }
}

/// What a sample belongs to. Two readings share a reference only when the
/// interface, the network and the gateway all match.
struct GatewayLatencyIdentity: Codable, Equatable, Sendable {
    let interface: String
    let ssid: String
    let bssid: String
    let gateway: String

    /// A probe without an interface, a BSSID or a gateway has no identity, so
    /// its reading cannot start or extend a reference.
    var isComparable: Bool {
        !interface.isEmpty && !bssid.isEmpty && !gateway.isEmpty
    }

    func matches(_ other: GatewayLatencyIdentity) -> Bool {
        interface.caseInsensitiveCompare(other.interface) == .orderedSame
            && bssid.caseInsensitiveCompare(other.bssid) == .orderedSame
            && ssid == other.ssid
            && gateway == other.gateway
    }
}

/// A network's gateway-latency reference: the median of the quiet window and
/// the median absolute deviation around it, which one bad minute cannot move.
struct GatewayLatencyReference: Equatable, Sendable {
    let median: Double
    let mad: Double
    let sampleCount: Int
    let windowStart: Date
    /// The newest sample the reference was built from.
    let latest: Date

    /// Median ± max(3 × MAD, 1 ms). The floor keeps a link that never moved
    /// from calling a reading one millisecond away an outlier.
    var lowerBound: Double { max(0, median - max(3 * mad, 1)) }
    var upperBound: Double { median + max(3 * mad, 1) }

    func contains(_ milliseconds: Double) -> Bool {
        milliseconds >= lowerBound && milliseconds <= upperBound
    }
}

/// The bounded store of gateway samples, persisted next to `monitor.json`.
struct GatewayLatencyBaseline: Codable, Equatable, Sendable {
    var samples: [GatewayLatencySample] = []

    /// A comparison needs this many samples from the same link.
    static let minimumReferenceSamples = 12
    /// The reference is built from the quiet day that ends with the newest
    /// reading for the link, not from the last day before now: a link that was
    /// not observed this morning still has its reference.
    static let referenceWindow: TimeInterval = 24 * 60 * 60
    /// A reference older than this is shown as stale instead of compared.
    static let staleAfter: TimeInterval = 12 * 60 * 60
    /// Samples older than this are dropped on write.
    static let retention: TimeInterval = 30 * 24 * 60 * 60
    static let maximumSamples = 600

    init() {}

    private enum CodingKeys: String, CodingKey {
        case samples
    }

    /// Tolerates a file written before a field existed instead of discarding
    /// the whole history.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        samples = try container.decodeIfPresent([GatewayLatencySample].self, forKey: .samples) ?? []
    }

    var latestSample: GatewayLatencySample? { samples.last }

    mutating func record(_ sample: GatewayLatencySample, now: Date? = nil) {
        samples.append(sample)
        trim(now: now ?? sample.at)
    }

    mutating func trim(now: Date) {
        let cutoff = now.addingTimeInterval(-Self.retention)
        // Sort first: `suffix` keeps the newest readings, which is only true
        // once the array is in time order.
        samples.sort { $0.at < $1.at }
        samples = Array(samples.filter { $0.at >= cutoff }.suffix(Self.maximumSamples))
    }

    /// The reference for one link, or nil when the link has fewer than
    /// `minimumReferenceSamples` readings inside the window. `excluding` keeps
    /// the reading being judged out of its own reference.
    func reference(
        for identity: GatewayLatencyIdentity, now: Date = Date(), excluding: UUID? = nil
    ) -> GatewayLatencyReference? {
        let matching = samples.filter { sample in
            sample.id != excluding && sample.at <= now && sample.identity.matches(identity)
        }
        guard let latest = matching.map(\.at).max() else { return nil }
        let cutoff = latest.addingTimeInterval(-Self.referenceWindow)
        let window = matching.filter { $0.at >= cutoff }
        guard window.count >= Self.minimumReferenceSamples else { return nil }
        let values = window.map(\.milliseconds)
        let median = Self.median(values)
        let deviation = Self.median(values.map { abs($0 - median) })
        return GatewayLatencyReference(
            median: median, mad: deviation, sampleCount: values.count,
            windowStart: cutoff, latest: latest)
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }
}

/// What the latest reading means against its reference.
enum GatewayLatencyVerdict: Equatable, Sendable {
    /// No reference for this link yet (new network, or too few samples).
    case noReference(needed: Int)
    /// The reference is older than `GatewayLatencyBaseline.staleAfter`.
    case stale(GatewayLatencyReference)
    case within(GatewayLatencyReference)
    case outside(GatewayLatencyReference)
}

enum GatewayLatencyAssessor {
    /// Compares one reading with the reference built from the other readings of
    /// the same link. There is deliberately no "healthy" or "poor" verdict: a
    /// number inside the reference is not a statement about the whole network.
    static func assess(
        _ sample: GatewayLatencySample?, baseline: GatewayLatencyBaseline, now: Date = Date()
    ) -> GatewayLatencyVerdict {
        guard let sample, sample.at <= now else {
            return .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples)
        }
        guard
            let reference = baseline.reference(
                for: sample.identity, now: now, excluding: sample.id)
        else {
            return .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples)
        }
        if now.timeIntervalSince(reference.latest) > GatewayLatencyBaseline.staleAfter {
            return .stale(reference)
        }
        return reference.contains(sample.milliseconds)
            ? .within(reference) : .outside(reference)
    }
}
