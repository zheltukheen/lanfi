import Foundation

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

    /// RGB components in 0...1 for an RSSI value; values outside the scale
    /// clamp to the nearest end of the ramp.
    static func rgb(
        _ rssi: Double, scale: Scale = .standard
    ) -> (r: Double, g: Double, b: Double) {
        let t = min(max((rssi - scale.lower) / scale.span, 0), 1)
        // Four anchor stops: red → orange → yellow → green.
        return interpolate(t: t)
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

    /// 0 → red (-90 dBm), 0.5 → yellow (-65 dBm), 1 → green (-40 dBm).
    static func interpolate(t rawT: Double) -> (r: Double, g: Double, b: Double) {
        let t = min(max(rawT, 0), 1)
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
}

/// Memoises the interpolated survey heat grid so hover redraws and layout
/// passes never re-run IDW over every cell. The grid is recomputed only
/// when the input fingerprint or the cell dimensions change.
final class HeatGridCache: ObservableObject {
    struct Grid {
        let columns: Int
        let rows: Int
        /// Row-major RSSI per cell; nil marks cells with no usable sample.
        let cells: [Int?]
    }

    private var storedKey: String = ""
    private var storedGrid: Grid?

    func grid(
        columns: Int,
        rows: Int,
        key: String,
        compute: (_ column: Int, _ row: Int) -> Int?
    ) -> Grid {
        if let storedGrid, storedKey == key,
            storedGrid.columns == columns, storedGrid.rows == rows
        {
            return storedGrid
        }
        var cells = [Int?](repeating: nil, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                cells[row * columns + column] = compute(column, row)
            }
        }
        let grid = Grid(columns: columns, rows: rows, cells: cells)
        storedGrid = grid
        storedKey = key
        return grid
    }

    func invalidate() {
        storedKey = ""
        storedGrid = nil
    }
}
