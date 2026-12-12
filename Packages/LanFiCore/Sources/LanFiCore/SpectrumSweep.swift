import Foundation

/// A single frequency sweep from a hardware spectrum analyzer
/// (RF Explorer over serial, or an imported CSV trace such as a Wi-Spy
/// Chanalyzer export). Amplitudes are dBm, one per frequency step.
public struct SpectrumSweep: Equatable, Sendable {
    public let source: String
    public let capturedAt: Date
    public let startMHz: Double
    public let stepMHz: Double
    /// dBm values, `startMHz + index * stepMHz` each.
    public let amplitudes: [Double]

    public init(
        source: String, capturedAt: Date, startMHz: Double, stepMHz: Double, amplitudes: [Double]
    ) {
        self.source = source
        self.capturedAt = capturedAt
        self.startMHz = startMHz
        self.stepMHz = stepMHz
        self.amplitudes = amplitudes
    }

    public var pointCount: Int { amplitudes.count }
    public var spanMHz: Double { stepMHz * Double(max(pointCount - 1, 0)) }
    public var endMHz: Double { startMHz + spanMHz }

    public func frequencyMHz(at index: Int) -> Double {
        startMHz + stepMHz * Double(index)
    }

    /// Index and value of the strongest sample, if any.
    public func peak() -> (index: Int, mhz: Double, dbm: Double)? {
        guard let max = amplitudes.max(), let index = amplitudes.firstIndex(of: max) else { return nil }
        return (index, frequencyMHz(at: index), max)
    }

    /// At most `limit` evenly spaced points across the sweep, always
    /// including the first and the last sample. The accessibility graph
    /// reads these instead of every bin of a dense sweep, so the pitch
    /// still follows the trace but the point list stays small.
    public func accessibilityPoints(limit: Int = 200) -> [(mhz: Double, dbm: Double)] {
        guard pointCount > 0, limit > 0 else { return [] }
        if pointCount <= limit {
            return amplitudes.enumerated().map { index, dbm in
                (mhz: frequencyMHz(at: index), dbm: dbm)
            }
        }
        let step = Double(pointCount - 1) / Double(limit - 1)
        return (0..<limit).map { slot in
            let index = min(pointCount - 1, Int((Double(slot) * step).rounded()))
            return (mhz: frequencyMHz(at: index), dbm: amplitudes[index])
        }
    }

    /// Element-wise maximum. Returns nil when the grids do not match,
    /// so a max-hold trace never silently mixes different spans.
    public func maxHold(with other: SpectrumSweep) -> SpectrumSweep? {
        guard isSameGrid(as: other) else { return nil }
        return SpectrumSweep(
            source: source,
            capturedAt: other.capturedAt,
            startMHz: startMHz,
            stepMHz: stepMHz,
            amplitudes: zip(amplitudes, other.amplitudes).map(max)
        )
    }

    public func isSameGrid(as other: SpectrumSweep) -> Bool {
        abs(startMHz - other.startMHz) < 0.001
            && abs(stepMHz - other.stepMHz) < 0.000001
            && pointCount == other.pointCount
    }
}
