import Foundation
import LanFiCore

/// Continuous heatmap colour ramp from red (weak) through orange and
/// yellow to green (strong). Pure functions only, so the mapping is
/// unit-testable without SwiftUI.
enum HeatPalette {
    /// Range the ramp spans when nothing better is known, in dBm.
    static let range: ClosedRange<Double> = -90...(-40)

    /// The dBm window the ramp is painted over. A measured survey can span its
    /// own weakest and strongest reading, the way NetSpot's “smart range” does,
    /// so a clean office does not look uniformly green.
    struct Scale: Equatable {
        let lower: Double
        let upper: Double

        static let standard = Scale(lower: range.lowerBound, upper: range.upperBound)

        var span: Double { max(upper - lower, 1) }
        var isMeasured: Bool { self != .standard }
    }

    /// Builds a scale from survey values: the outer tenth on each side is
    /// dropped so one outlier cannot flatten the whole map, a too-narrow span
    /// is widened, and the result stays inside a readable dBm window.
    /// A window centred on a few readings, in the layer's own unit. Used when
    /// the walk has fewer than four values: the dBm standard window would put
    /// every latency reading at the same end of the ramp.
    static func window(_ values: [Int], minimumSpan: Double) -> Scale? {
        guard let low = values.min(), let high = values.max() else { return nil }
        let span = max(minimumSpan, Double(high - low))
        let center = (Double(low) + Double(high)) / 2
        return Scale(lower: (center - span / 2).rounded(), upper: (center + span / 2).rounded())
    }

    static func measured(
        _ values: [Int], minimumSpan: Double = 10, clampToDbm: Bool = true
    ) -> Scale {
        guard values.count >= 4 else { return .standard }
        let sorted = values.sorted()
        let lastIndex = sorted.count - 1
        let low = Double(sorted[Int((Double(lastIndex) * 0.1).rounded())])
        let high = Double(sorted[max(0, Int((Double(lastIndex) * 0.9).rounded()))])
        var span = max(minimumSpan, high - low)
        span = min(span, 60)
        var lower = (low + high) / 2 - span / 2
        var upper = lower + span
        // Only a received-power window is clamped into the dBm range; an SNR
        // value of 35 dB would otherwise be pushed off the top of the ramp.
        if clampToDbm {
            if lower < -100 {
                upper += -100 - lower
                lower = -100
            }
            if upper > -20 {
                lower -= upper - (-20)
                upper = -20
            }
        }
        return Scale(lower: lower.rounded(), upper: upper.rounded())
    }

    /// RGB components in 0...1 for a value; values outside the scale clamp to
    /// the nearest end of the ramp. `reversed` is for a layer where a smaller
    /// number is better (noise, latency, issues), so the ramp still reads
    /// red = bad, green = good.
    static func rgb(
        _ value: Double, scale: Scale = .standard, reversed: Bool = false
    ) -> (r: Double, g: Double, b: Double) {
        let t = min(max((value - scale.lower) / scale.span, 0), 1)
        // Four anchor stops: red → orange → yellow → green.
        return interpolate(t: reversed ? 1 - t : t)
    }

    /// The ramp sampled evenly, for a legend that must show the same colours as
    /// the map in the same direction.
    static func gradientStops(count: Int = 5, reversed: Bool = false) -> [Double] {
        let steps = max(2, count)
        return (0..<steps).map { index in
            let t = Double(index) / Double(steps - 1)
            return reversed ? 1 - t : t
        }
    }

    /// One colour per band for the categorical layer: blue 2.4 GHz, green
    /// 5 GHz, purple 6 GHz, grey for a radio whose band LanFi could not name.
    static func bandRGB(_ band: Int) -> (r: Double, g: Double, b: Double) {
        switch band {
        case 1: return (0.20, 0.55, 0.95)
        case 2: return (0.15, 0.75, 0.40)
        case 3: return (0.62, 0.35, 0.90)
        default: return (0.55, 0.55, 0.58)
        }
    }

    /// One colour per 802.11 generation for the PHY-mode layer. Unknown is
    /// grey, so a point without a stored generation is never painted as 11b.
    static func phyRGB(_ generation: Int) -> (r: Double, g: Double, b: Double) {
        switch generation {
        case 1: return (0.55, 0.45, 0.30)  // 11b
        case 2: return (0.20, 0.65, 0.70)  // 11a
        case 3: return (0.20, 0.45, 0.90)  // 11g
        case 4: return (0.18, 0.75, 0.40)  // 11n
        case 5: return (0.95, 0.60, 0.15)  // 11ac
        case 6: return (0.60, 0.35, 0.90)  // 11ax
        case 7: return (0.90, 0.35, 0.65)  // 11be
        default: return (0.55, 0.55, 0.58)  // unknown
        }
    }

    /// 0 → red (-90 dBm), 0.5 → yellow (-65 dBm), 1 → green (-40 dBm). With
    /// the colour-blind-safe palette on, the red–green ramp is replaced by a
    /// cividis-like blue → grey → yellow one whose lightness only increases:
    /// it stays readable for every common deficiency and still has a clear
    /// "dull = bad, bright = good" direction.
    static func interpolate(t rawT: Double) -> (r: Double, g: Double, b: Double) {
        let t = min(max(rawT, 0), 1)
        if AccessibilityPalette.isEnabled { return accessibleInterpolate(t: t) }
        let stops: [(Double, (Double, Double, Double))] = [
            (0.00, (0.85, 0.16, 0.12)),  // red
            (0.33, (0.95, 0.55, 0.10)),  // orange
            (0.50, (0.93, 0.82, 0.15)),  // yellow
            (1.00, (0.18, 0.85, 0.35)),  // green
        ]
        for index in stops.indices.dropLast() {
            let (t0, c0) = stops[index]
            let (t1, c1) = stops[index + 1]
            if t >= t0, t <= t1 {
                let local = (t - t0) / (t1 - t0)
                return (
                    r: c0.0 + (c1.0 - c0.0) * local,
                    g: c0.1 + (c1.1 - c0.1) * local,
                    b: c0.2 + (c1.2 - c0.2) * local
                )
            }
        }
        return (r: stops.last!.1.0, g: stops.last!.1.1, b: stops.last!.1.2)
    }

    private static func accessibleInterpolate(t: Double) -> (r: Double, g: Double, b: Double) {
        let stops: [(Double, (Double, Double, Double))] = [
            (0.00, (0.00, 0.13, 0.30)),
            (0.25, (0.16, 0.28, 0.47)),
            (0.50, (0.37, 0.42, 0.50)),
            (0.75, (0.65, 0.60, 0.39)),
            (1.00, (0.99, 0.90, 0.14)),
        ]
        for index in stops.indices.dropLast() {
            let (t0, c0) = stops[index]
            let (t1, c1) = stops[index + 1]
            if t >= t0, t <= t1 {
                let local = (t - t0) / (t1 - t0)
                return (
                    r: c0.0 + (c1.0 - c0.0) * local,
                    g: c0.1 + (c1.1 - c0.1) * local,
                    b: c0.2 + (c1.2 - c0.2) * local
                )
            }
        }
        return stops.last!.1
    }
}

/// One built heatmap: row-major values with nil for a cell that has no
/// reading. A plain value, shared by the view, the report and the export.
struct SurveyHeatGrid: Equatable, Sendable {
    let columns: Int
    let rows: Int
    /// Row-major RSSI per cell; nil marks cells with no usable sample.
    let cells: [Int?]

    subscript(column: Int, row: Int) -> Int? {
        guard column >= 0, column < columns, row >= 0, row < rows else { return nil }
        return cells[row * columns + column]
    }
}

/// One VoiceOver point for the floor-plan heatmap: the average (or, for a
/// categorical layer, the most common) reading of one horizontal band of
/// cells, and the plan fraction on both axes. A missing band is a gap in
/// the audio graph, never a zero.
struct SurveyHeatAccessibilityPoint: Equatable, Sendable {
    /// Plan fraction of the band centre on the vertical axis, 0 at the top.
    let position: Double
    /// The band's average (or most common) reading, in the layer's unit.
    let value: Double
}

extension SurveyHeatGrid {
    /// Reduces the grid to at most `limit` horizontal bands for the
    /// VoiceOver audio graph. Numeric layers average the non-nil cells of a
    /// band; categorical layers (Band, PHY mode) take the most common cell
    /// value, because an average of two bands is a third band that never
    /// existed. A band with no reading yields no point at all.
    func accessibilityPoints(
        layer: SurveyHeatLayer, limit: Int = 20
    ) -> [SurveyHeatAccessibilityPoint] {
        let bandCount = Swift.min(limit, rows)
        guard bandCount > 0, columns > 0 else { return [] }
        var points: [SurveyHeatAccessibilityPoint] = []
        for band in 0..<bandCount {
            let firstRow = band * rows / bandCount
            let lastRow = max(firstRow + 1, (band + 1) * rows / bandCount)
            var values: [Int] = []
            for row in firstRow..<Swift.min(lastRow, rows) {
                for column in 0..<columns {
                    if let value = self[column, row] { values.append(value) }
                }
            }
            guard !values.isEmpty else { continue }
            let value: Double
            if layer.isCategorical {
                var counts: [Int: Int] = [:]
                for item in values { counts[item, default: 0] += 1 }
                value = Double(counts.max { $0.value < $1.value }?.key ?? values[0])
            } else {
                value = Double(values.reduce(0, +)) / Double(values.count)
            }
            points.append(
                SurveyHeatAccessibilityPoint(
                    position: (Double(firstRow) + Double(lastRow)) / (2 * Double(rows)),
                    value: value))
        }
        return points
    }
}
