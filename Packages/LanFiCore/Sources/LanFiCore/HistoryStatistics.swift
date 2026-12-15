import Foundation

/// Summary statistics for one rolling signal series.
///
/// Values are kept in dBm or percent depending on the caller; the type only
/// describes the distribution, not the unit.
public struct HistoryStatistics: Equatable {
    public let count: Int
    public let minimum: Int
    public let maximum: Int
    public let average: Double
    public let p95: Int

    public init?(values: [Int]) {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        count = sorted.count
        minimum = sorted[0]
        maximum = sorted[sorted.count - 1]
        average = Double(values.reduce(0, +)) / Double(values.count)
        let rank = Int(ceil(Double(values.count) * 0.95)) - 1
        p95 = sorted[max(0, min(sorted.count - 1, rank))]
    }

    public var averageRounded: Int { Int(average.rounded()) }
}

extension Array where Element == Int {
    /// At most `limit` evenly spaced values for the VoiceOver audio graph,
    /// always including the first and the last. A long rolling history
    /// stays a short list while the pitch still follows the series.
    public func accessibilityPoints(limit: Int = 200) -> [Int] {
        guard !isEmpty, limit > 0 else { return [] }
        if count <= limit { return self }
        let step = Double(count - 1) / Double(limit - 1)
        return (0..<limit).map { slot in
            self[Swift.min(count - 1, Int((Double(slot) * step).rounded()))]
        }
    }
}

/// One named series for the inspector VoiceOver graphs: signal, noise and
/// SNR share one chart, utilization is its own. A missing noise or SNR
/// value is nil in the source array and stays a gap, never a zero.
public struct InspectorSeries: Equatable, Sendable {
    public let name: String
    public let values: [Int?]
    public let unit: String

    public init(name: String, values: [Int?], unit: String) {
        self.name = name
        self.values = values
        self.unit = unit
    }

    /// The non-nil values in sample order, downsampled for the audio graph.
    public var accessibilityValues: [Int] {
        values.compactMap { $0 }.accessibilityPoints()
    }
}
