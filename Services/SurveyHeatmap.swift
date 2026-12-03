import Foundation

/// Immutable snapshot of everything the survey heatmap needs. Building a grid
/// can take tens of milliseconds on a dense plan, so the request is copied to a
/// background task and the view only publishes the finished grid.
struct SurveyHeatmapRequest: Sendable {
    let columns: Int
    let rows: Int
    let cellSize: Double
    let pixelWidth: Double
    let pixelHeight: Double
    let samples: [SurveySample]
    let walls: [SurveyWall]
    let obstacles: [SurveyObstacle]
    let accessPoints: [SurveyAccessPoint]
    let predictiveMode: Bool
    let planWidthMeters: Double
    /// The plan fills the workspace, so one screen unit covers a different
    /// number of metres on X and Y. The predictor needs both scales, otherwise
    /// a stretched plan reports coverage for a square room.
    let planHeightMeters: Double
    /// Measured offset applied to the predictive model; zero keeps the raw
    /// free-space estimate.
    var calibrationDb: Double = 0
    var cutouts: [SurveyCutout] = []
    /// G9: which reading the grid paints. Measured layers interpolate the walk,
    /// predicted layers need the placed APs.
    var layer: SurveyHeatLayer = .signal
    var apCountThresholdDbm: Int = SurveyHeatLayer.apCountThresholdDbm
    /// G13 Scope A: the measured Mbps-vs-RSSI curve the predicted throughput
    /// layer reads. Nil (or a refused curve) leaves that layer empty.
    var throughputCurve: SurveyThroughputCurve? = nil

    var key: String {
        var parts = [
            "\(columns)x\(rows)",
            "pixel:\(pixelWidth)x\(pixelHeight)",
            "cell:\(cellSize)",
            predictiveMode ? "predictive" : "measured",
            layer.rawValue,
        ]
        for sample in samples {
            parts.append("s:\(sample.id.uuidString):\(sample.x):\(sample.y):\(sample.rssi)")
        }
        for wall in walls {
            parts.append("w:\(wall.id.uuidString):\(wall.x1):\(wall.y1):\(wall.x2):\(wall.y2):\(wall.attenuationDb)")
        }
        for obstacle in obstacles {
            parts.append("o:\(obstacle.id.uuidString):\(obstacle.attenuationDb)")
            for point in obstacle.points {
                parts.append("\(point.x):\(point.y)")
            }
        }
        for ap in accessPoints {
            parts.append("a:\(ap.id.uuidString):\(ap.x):\(ap.y):\(ap.band):\(ap.channel):\(ap.txPowerDbm)")
        }
        parts.append("plan:\(planWidthMeters)x\(planHeightMeters)")
        parts.append("cal:\(calibrationDb)")
        if let throughputCurve {
            parts.append("tp:\(throughputCurve.signature)")
        }
        for cutout in cutouts {
            parts.append("c:\(cutout.id.uuidString)")
            for point in cutout.points { parts.append("\(point.x):\(point.y)") }
        }
        return parts.joined(separator: "|")
    }

    /// Yields the grid after every `chunkRows` rows, then a final complete
    /// grid. The view can paint the first rows while the rest is computed.
    func stream(chunkRows: Int = 16) -> AsyncStream<HeatGridCache.Grid> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                var cells = [Int?](repeating: nil, count: max(0, columns * rows))
                guard columns > 0, rows > 0, pixelWidth > 0, pixelHeight > 0 else {
                    continuation.yield(
                        HeatGridCache.Grid(columns: columns, rows: rows, cells: cells))
                    continuation.finish()
                    return
                }

                let chunk = max(1, chunkRows)
                for row in 0..<rows {
                    if Task.isCancelled { break }
                    let ny = (Double(row) * cellSize + cellSize / 2) / pixelHeight
                    for column in 0..<columns {
                        let nx = (Double(column) * cellSize + cellSize / 2) / pixelWidth
                        cells[row * columns + column] = estimate(nx: nx, ny: ny)
                    }
                    if (row + 1) % chunk == 0 {
                        continuation.yield(
                            HeatGridCache.Grid(columns: columns, rows: rows, cells: cells))
                    }
                }
                continuation.yield(
                    HeatGridCache.Grid(columns: columns, rows: rows, cells: cells))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func build() -> HeatGridCache.Grid {
        var cells = [Int?](repeating: nil, count: columns * rows)
        guard columns > 0, rows > 0, pixelWidth > 0, pixelHeight > 0 else {
            return HeatGridCache.Grid(columns: columns, rows: rows, cells: cells)
        }

        for row in 0..<rows {
            let ny = (Double(row) * cellSize + cellSize / 2) / pixelHeight
            for column in 0..<columns {
                let nx = (Double(column) * cellSize + cellSize / 2) / pixelWidth
                cells[row * columns + column] = estimate(nx: nx, ny: ny)
            }
        }
        return HeatGridCache.Grid(columns: columns, rows: rows, cells: cells)
    }

    /// Nearest survey point in plan metres, so a stretched plan does not bias
    /// the pick towards one axis.
    private func nearestSample(nx: Double, ny: Double) -> SurveySample? {
        let width = max(planWidthMeters, 1)
        let height = max(planHeightMeters, 1)
        return samples.min { left, right in
            let leftDistance =
                pow((left.x - nx) * width, 2) + pow((left.y - ny) * height, 2)
            let rightDistance =
                pow((right.x - nx) * width, 2) + pow((right.y - ny) * height, 2)
            return leftDistance < rightDistance
        }
    }

    private func estimate(nx: Double, ny: Double) -> Int? {
        guard !cutouts.contains(where: { $0.contains(x: nx, y: ny) }) else { return nil }
        switch layer {
        case .signal:
            if predictiveMode && !accessPoints.isEmpty {
                return SurveyPredictor.estimate(
                    x: nx, y: ny, accessPoints: accessPoints, walls: walls,
                    obstacles: obstacles, planWidthMeters: planWidthMeters,
                    planHeightMeters: planHeightMeters, calibrationDb: calibrationDb,
                    cutouts: cutouts)
            }
            guard !samples.isEmpty else { return nil }
            return SurveyInterpolator.estimate(
                x: nx, y: ny, samples: samples, walls: walls, obstacles: obstacles)
        case .noise, .snr:
            // A point recorded one serving radio; noise and SNR exist only where
            // the walk measured them.
            guard !predictiveMode else { return nil }
            let usable = samples.filter {
                SurveyHeatLayer.measuredValue($0, layer: layer) != nil
            }
            guard !usable.isEmpty else { return nil }
            return SurveyInterpolator.estimate(
                x: nx, y: ny, samples: usable, walls: walls, obstacles: obstacles,
                value: { SurveyHeatLayer.measuredValue($0, layer: layer) ?? $0.rssi },
                appliesWallLoss: false)
        case .band:
            // A band is a category, not a number: interpolating between 5 and
            // 6 GHz would invent a 5.5 GHz radio. Predictive mode paints the
            // strongest placed AP's band; a measured walk paints the band of
            // the nearest survey point.
            if predictiveMode {
                guard !accessPoints.isEmpty else { return nil }
                let predictions = SurveyPredictor.predictions(
                    x: nx, y: ny, accessPoints: accessPoints, walls: walls,
                    obstacles: obstacles, planWidthMeters: planWidthMeters,
                    planHeightMeters: planHeightMeters, calibrationDb: calibrationDb,
                    cutouts: cutouts)
                guard let strongest = predictions.max(by: { $0.rssi < $1.rssi }) else {
                    return nil
                }
                return SurveyHeatLayer.bandIndex(
                    forAccessPointBand: strongest.accessPoint.band)
            }
            guard let nearest = nearestSample(nx: nx, ny: ny) else { return nil }
            return nearest.band?.rawValue
        case .throughput:
            if predictiveMode {
                // G13 Scope A: a planned cell gets a rate only from the
                // measured curve, and only when the strongest predicted radio's
                // level falls inside the range the walk actually covered.
                guard let curve = throughputCurve, curve.isUsable, !accessPoints.isEmpty
                else { return nil }
                let predictions = SurveyPredictor.predictions(
                    x: nx, y: ny, accessPoints: accessPoints, walls: walls,
                    obstacles: obstacles, planWidthMeters: planWidthMeters,
                    planHeightMeters: planHeightMeters, calibrationDb: calibrationDb,
                    cutouts: cutouts)
                guard let strongest = predictions.max(by: { $0.rssi < $1.rssi }) else {
                    return nil
                }
                return curve.throughput(forRssi: strongest.rssi).map { Int($0.rounded()) }
            }
            // Measured mode paints only points where the user ran a test.
            let usable = samples.filter {
                SurveyHeatLayer.measuredValue($0, layer: layer) != nil
            }
            guard !usable.isEmpty else { return nil }
            return SurveyInterpolator.estimate(
                x: nx, y: ny, samples: usable, walls: walls, obstacles: obstacles,
                value: { SurveyHeatLayer.measuredValue($0, layer: layer) ?? 0 },
                appliesWallLoss: false)
        case .apCount, .interference:
            guard predictiveMode, !accessPoints.isEmpty else { return nil }
            let predictions = SurveyPredictor.predictions(
                x: nx, y: ny, accessPoints: accessPoints, walls: walls,
                obstacles: obstacles, planWidthMeters: planWidthMeters,
                planHeightMeters: planHeightMeters, calibrationDb: calibrationDb,
                cutouts: cutouts)
            if layer == .apCount {
                return SurveyHeatMetrics.accessPointCount(
                    predictions, thresholdDbm: apCountThresholdDbm)
            }
            return SurveyHeatMetrics.interferenceDb(predictions)
        }
    }
}
