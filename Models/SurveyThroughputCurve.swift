import Foundation

/// G13 Scope A — achieved throughput measured against RSSI, from the user's own
/// survey points.
///
/// The curve is deliberately narrow: every point is one `networkQuality` run
/// attached to a walk sample, so a bucket is a measured rate at a measured
/// level on one adapter and one network. It refuses to speak outside what it
/// saw — fewer than 12 pairs or less than 25 dB of measured spread is not a
/// curve, and a lookup outside the measured RSSI range returns nil instead of
/// extrapolating.
struct SurveyThroughputCurve: Equatable, Sendable {
    struct Bucket: Equatable, Sendable {
        /// Lower edge of the bucket in dBm (a multiple of `bucketWidthDb`).
        let rssi: Int
        /// Median achieved download of the points in the bucket.
        let mbps: Double
        let count: Int
    }

    enum Refusal: Equatable, Sendable {
        case noMeasurements
        case tooFewPairs(have: Int, need: Int)
        case narrowSpread(haveDb: Int, needDb: Int)
    }

    /// The band the pairs were recorded on, when the walk knows it; nil for a
    /// curve that mixes bands (or a walk that did not store one).
    let band: WiFiBand?
    let buckets: [Bucket]
    let pairCount: Int
    let rssiRange: ClosedRange<Int>?
    let spreadDb: Int
    let refusal: Refusal?

    static let minPairs = 12
    static let minSpreadDb = 25
    static let bucketWidthDb = 5

    var isUsable: Bool { refusal == nil && !buckets.isEmpty }

    /// One point per bucket for the VoiceOver audio graph: bucket RSSI on x,
    /// median measured Mbps on y. Buckets are sorted weakest to strongest,
    /// so the pitch climbs with the signal.
    var accessibilityPoints: [(rssi: Double, mbps: Double)] {
        buckets.map { (rssi: Double($0.rssi), mbps: $0.mbps) }
    }

    /// Builds the curve from the walk's own measured points. `band` restricts
    /// the pairs to one band; without it, bands are mixed and the caller should
    /// say so.
    static func build(from samples: [SurveySample], band: WiFiBand? = nil) -> SurveyThroughputCurve {
        let pairs = samples.filter { sample in
            guard sample.downloadMbps != nil else { return false }
            guard let band else { return true }
            return sample.band == band
        }
        guard !pairs.isEmpty else {
            return SurveyThroughputCurve(
                band: band, buckets: [], pairCount: 0, rssiRange: nil, spreadDb: 0,
                refusal: .noMeasurements)
        }

        var grouped: [Int: [Double]] = [:]
        for sample in pairs {
            guard let mbps = sample.downloadMbps else { continue }
            let key = bucketKey(for: sample.rssi)
            grouped[key, default: []].append(mbps)
        }
        let buckets =
            grouped
            .map { key, values in
                Bucket(rssi: key, mbps: median(values), count: values.count)
            }
            .sorted { $0.rssi < $1.rssi }

        let levels = pairs.map(\.rssi)
        let low = levels.min() ?? 0
        let high = levels.max() ?? 0
        let spread = high - low

        let refusal: Refusal?
        if pairs.count < minPairs {
            refusal = .tooFewPairs(have: pairs.count, need: minPairs)
        } else if spread < minSpreadDb {
            refusal = .narrowSpread(haveDb: spread, needDb: minSpreadDb)
        } else {
            refusal = nil
        }

        return SurveyThroughputCurve(
            band: band, buckets: buckets, pairCount: pairs.count, rssiRange: low...high,
            spreadDb: spread, refusal: refusal)
    }

    /// Achieved Mbps at a signal level, linearly interpolated between the two
    /// nearest measured buckets. Nil outside the measured range and for a curve
    /// that refused.
    func throughput(forRssi rssi: Int) -> Double? {
        guard isUsable, let rssiRange, rssiRange.contains(rssi) else { return nil }
        guard let first = buckets.first, let last = buckets.last else { return nil }
        if rssi <= first.rssi { return first.mbps }
        if rssi >= last.rssi { return last.mbps }
        for index in buckets.indices.dropLast() {
            let lower = buckets[index]
            let upper = buckets[index + 1]
            guard rssi >= lower.rssi, rssi <= upper.rssi else { continue }
            let span = Double(upper.rssi - lower.rssi)
            guard span > 0 else { return lower.mbps }
            let t = (Double(rssi) - Double(lower.rssi)) / span
            return lower.mbps + (upper.mbps - lower.mbps) * t
        }
        return last.mbps
    }

    /// A stable fingerprint for the heatmap cache. Every field a lookup can
    /// change with is included: two curves with the same buckets but a
    /// different range or refusal state are not the same curve.
    var signature: String {
        buckets.map { "\($0.rssi):\(Int($0.mbps.rounded())):\($0.count)" }
            .joined(separator: ",")
            + "|band:\(band?.rawValue ?? 0)|pairs:\(pairCount)"
            + "|range:\(rssiRange?.lowerBound ?? 0)-\(rssiRange?.upperBound ?? 0)"
            + "|spread:\(spreadDb)|usable:\(isUsable)"
    }

    private static func bucketKey(for rssi: Int) -> Int {
        Int((Double(rssi) / Double(bucketWidthDb)).rounded(.down)) * bucketWidthDb
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }
}
