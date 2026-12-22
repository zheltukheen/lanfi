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
    /// G9 residue: the requirement the "issues" layer judges each point against.
    var requirement: SurveyRequirement? = nil
    /// Narrows a predictive layer to one placed AP, so a multi-AP plan can be
    /// read AP by AP. Nil means every AP.
    var selectedAccessPointID: UUID? = nil

    var key: String {
        var parts = [
            "\(columns)x\(rows)",
            "pixel:\(pixelWidth)x\(pixelHeight)",
            "cell:\(cellSize)",
            predictiveMode ? "predictive" : "measured",
            layer.rawValue,
        ]
        for sample in samples {
            // Every field a layer reads, so re-measuring a point or importing
            // a walk with noise floors repaints instead of showing the old grid.
            parts.append(
                "s:\(sample.id.uuidString):\(sample.x):\(sample.y):\(sample.rssi):"
                    + "\(sample.noiseDbm ?? -999):\(sample.band?.rawValue ?? 0):"
                    + "\(sample.downloadMbps ?? -1):\(sample.latencyMilliseconds ?? -1):"
                    + "\(sample.generation?.rawValue ?? -1):\(sample.uploadMbps ?? -1):"
                    + "\(sample.responsiveness ?? -1):\(sample.jitterMilliseconds ?? -1):"
                    + "\(sample.txRateMbps ?? -1):\(sample.neighborCount ?? -1):"
                    + "\(sample.secondarySignalDbm ?? -999):\(sample.lossPercent ?? -1):"
                    + "\(sample.channel ?? -1):\(sample.coChannelNeighbors ?? -1):"
                    + "\(sample.channelUtilization ?? -1)")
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
            parts.append(
                "a:\(ap.id.uuidString):\(ap.x):\(ap.y):\(ap.band):\(ap.channel):\(ap.txPowerDbm):"
                    + "\(ap.antennaPattern.rawValue):\(ap.antennaHeading)")
        }
        parts.append("apThreshold:\(apCountThresholdDbm)")
        parts.append("apSelected:\(selectedAccessPointID?.uuidString ?? "all")")
        parts.append("plan:\(planWidthMeters)x\(planHeightMeters)")
        parts.append("cal:\(calibrationDb)")
        if let throughputCurve {
            parts.append("tp:\(throughputCurve.signature)")
        }
        if let requirement {
            parts.append("req:\(requirement.isEnabled):\(requirement.summary)")
        }
        for cutout in cutouts {
            parts.append("c:\(cutout.id.uuidString)")
            for point in cutout.points { parts.append("\(point.x):\(point.y)") }
        }
        return parts.joined(separator: "|")
    }

    /// Yields the grid after every `chunkRows` rows, then a final complete
    /// grid. The view can paint the first rows while the rest is computed.
    func stream(chunkRows: Int = 16) -> AsyncStream<SurveyHeatGrid> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                var cells = [Int?](repeating: nil, count: max(0, columns * rows))
                guard columns > 0, rows > 0, pixelWidth > 0, pixelHeight > 0 else {
                    continuation.yield(
                        SurveyHeatGrid(columns: columns, rows: rows, cells: cells))
                    continuation.finish()
                    return
                }

                let chunk = max(1, chunkRows)
                let prepared = Preparation(samples: samples)
                for row in 0..<rows {
                    if Task.isCancelled { break }
                    // Cell centres in plan fractions. The renderer maps the same
                    // columns and rows onto its rect, stretched or not.
                    let ny = (Double(row) + 0.5) / Double(rows)
                    for column in 0..<columns {
                        let nx = (Double(column) + 0.5) / Double(columns)
                        cells[row * columns + column] = estimate(
                            nx: nx, ny: ny, prepared: prepared)
                    }
                    if (row + 1) % chunk == 0 {
                        continuation.yield(
                            SurveyHeatGrid(columns: columns, rows: rows, cells: cells))
                    }
                }
                continuation.yield(
                    SurveyHeatGrid(columns: columns, rows: rows, cells: cells))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// `isCancelled` is checked once per row: a pinch that changes the key
    /// every frame stops the previous grid instead of finishing it.
    func build(isCancelled: () -> Bool = { false }) -> SurveyHeatGrid {
        var cells = [Int?](repeating: nil, count: columns * rows)
        guard columns > 0, rows > 0, pixelWidth > 0, pixelHeight > 0 else {
            return SurveyHeatGrid(columns: columns, rows: rows, cells: cells)
        }

        let prepared = Preparation(samples: samples)
        for row in 0..<rows {
            if isCancelled() { break }
            let ny = (Double(row) + 0.5) / Double(rows)
            for column in 0..<columns {
                let nx = (Double(column) + 0.5) / Double(columns)
                cells[row * columns + column] = estimate(
                    nx: nx, ny: ny, prepared: prepared)
            }
        }
        return SurveyHeatGrid(columns: columns, rows: rows, cells: cells)
    }

    /// Per-layer sample lists, computed once per grid instead of once per
    /// cell: filtering the walk inside every cell allocated a new array
    /// hundreds of thousands of times on a dense plan.
    private struct Preparation {
        private var usable: [SurveyHeatLayer: [SurveySample]] = [:]

        init(samples: [SurveySample]) {
            for layer in SurveyHeatLayer.allCases where layer != .signal {
                let matching = samples.filter {
                    SurveyHeatLayer.measuredValue($0, layer: layer) != nil
                }
                if !matching.isEmpty { usable[layer] = matching }
            }
        }

        func samples(for layer: SurveyHeatLayer, all: [SurveySample]) -> [SurveySample] {
            layer == .signal ? all : (usable[layer] ?? [])
        }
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

    /// The placed APs a layer reads. One selected AP instead of all of them is
    /// the same code path with a shorter list.
    private var activeAccessPoints: [SurveyAccessPoint] {
        guard let selectedAccessPointID,
            accessPoints.contains(where: { $0.id == selectedAccessPointID })
        else { return accessPoints }
        return accessPoints.filter { $0.id == selectedAccessPointID }
    }

    private func estimate(nx: Double, ny: Double, prepared: Preparation) -> Int? {
        guard !cutouts.contains(where: { $0.contains(x: nx, y: ny) }) else { return nil }
        switch layer {
        case .signal:
            if predictiveMode {
                // With no placed AP there is no prediction. Falling back to the
                // measured walk here made a predictive screen silently show
                // measured heat.
                guard !activeAccessPoints.isEmpty else { return nil }
                return SurveyPredictor.estimate(
                    x: nx, y: ny, accessPoints: activeAccessPoints, walls: walls,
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
            let usable = prepared.samples(for: layer, all: samples)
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
                guard let strongest = predictions(x: nx, y: ny).max(by: { $0.rssi < $1.rssi })
                else { return nil }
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
                guard let curve = throughputCurve, curve.isUsable,
                    let strongest = predictions(x: nx, y: ny).max(by: { $0.rssi < $1.rssi })
                else { return nil }
                return curve.throughput(forRssi: strongest.rssi).map { Int($0.rounded()) }
            }
            // Measured mode paints only points where the user ran a test.
            let usable = prepared.samples(for: layer, all: samples)
            guard !usable.isEmpty else { return nil }
            return SurveyInterpolator.estimate(
                x: nx, y: ny, samples: usable, walls: walls, obstacles: obstacles,
                value: { SurveyHeatLayer.measuredValue($0, layer: layer) ?? 0 },
                appliesWallLoss: false)
        case .upload, .latency, .responsiveness, .jitter, .txRate, .secondarySignal, .packetLoss,
            .channelLoad:
            // A network rate or delay is not an RF level: walls do not attenuate it,
            // and the predictor cannot invent one from an AP placement. The
            // secondary level is measured on another radio's path, so the
            // serving path's walls do not apply to it either.
            guard !predictiveMode else { return nil }
            let usable = prepared.samples(for: layer, all: samples)
            guard !usable.isEmpty else { return nil }
            return SurveyInterpolator.estimate(
                x: nx, y: ny, samples: usable, walls: walls, obstacles: obstacles,
                value: { SurveyHeatLayer.measuredValue($0, layer: layer) ?? 0 },
                appliesWallLoss: false)
        case .neighbors, .coChannel:
            // A count at a point is not a field: the nearest point's count is
            // the honest answer, not a blended average of six and zero.
            guard !predictiveMode, let nearest = nearestSample(nx: nx, ny: ny) else {
                return nil
            }
            return layer == .neighbors ? nearest.neighborCount : nearest.coChannelNeighbors
        case .generation:
            // A generation is a category, and a placed AP has no measured one.
            guard !predictiveMode, let nearest = nearestSample(nx: nx, ny: ny) else {
                return nil
            }
            return nearest.generation?.rawValue
        case .issues:
            // One bit per point: interpolating pass/fail would paint a
            // "half an issue" zone that no measurement supports.
            guard !predictiveMode, let requirement, requirement.isEnabled,
                let nearest = nearestSample(nx: nx, ny: ny)
            else { return nil }
            return SurveyHeatLayer.measuredValue(
                nearest, layer: layer, requirement: requirement)
        case .apCount, .interference:
            guard predictiveMode else { return nil }
            let predicted = predictions(x: nx, y: ny)
            guard !predicted.isEmpty else { return nil }
            if layer == .apCount {
                return SurveyHeatMetrics.accessPointCount(
                    predicted, thresholdDbm: apCountThresholdDbm)
            }
            return SurveyHeatMetrics.interferenceDb(predicted)
        }
    }

    /// The placed radios predicted at a cell. Three layers (band, throughput,
    /// AP count/interference) each wrote this prediction call out in full.
    private func predictions(x: Double, y: Double) -> [SurveyPredictor.Prediction] {
        guard !activeAccessPoints.isEmpty else { return [] }
        return SurveyPredictor.predictions(
            x: x, y: y, accessPoints: activeAccessPoints, walls: walls,
            obstacles: obstacles, planWidthMeters: planWidthMeters,
            planHeightMeters: planHeightMeters, calibrationDb: calibrationDb,
            cutouts: cutouts)
    }
}

/// How far a drawn cell may trust an interpolated reading. One rule for the
/// interactive plan and the PDF report, so the two cannot disagree.
enum SurveyHeatConfidence {
    /// Metres from the nearest measured point at which the heat fades out.
    static let radiusMeters = 5.0

    static func value(
        x: Double, y: Double, samples: [SurveySample],
        planWidthMeters: Double, planHeightMeters: Double,
        radius: Double = radiusMeters
    ) -> Double {
        let radius = max(radius, 0.5)
        var nearest = Double.greatestFiniteMagnitude
        for sample in samples {
            let dx = (sample.x - x) * max(planWidthMeters, 1)
            let dy = (sample.y - y) * max(planHeightMeters, 1)
            nearest = min(nearest, (dx * dx + dy * dy).squareRoot())
        }
        guard nearest.isFinite else { return 0 }
        return max(0, 1 - nearest / radius)
    }
}

/// Maps a grid onto the drawn rect. The grid resolution and the rect rarely
/// divide evenly, so the cells are stretched instead of leaving an unpainted
/// strip at the right and bottom edges.
enum SurveyHeatGeometry {
    /// The largest rectangle inside `rect` that holds the plan at its own
    /// aspect ratio, centred. Without an image the rect is used as it is.
    static func fittedRect(imageSize: CGSize?, in rect: CGRect) -> CGRect {
        guard let imageSize, imageSize.width > 0, imageSize.height > 0,
            rect.width > 0, rect.height > 0
        else { return rect }
        let scale = min(rect.width / imageSize.width, rect.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        return CGRect(
            x: rect.minX + (rect.width - width) / 2,
            y: rect.minY + (rect.height - height) / 2,
            width: width, height: height)
    }

    /// Limit bitmap memory and grid work even for a very tall floor plan.
    static func exportSize(aspect: Double) -> CGSize {
        guard aspect.isFinite, aspect > 0 else { return CGSize(width: 1600, height: 1600) }
        let width = min(1600, 3200 / aspect)
        return CGSize(width: max(1, width), height: max(1, width * aspect))
    }

    static func cellSize(rect: CGRect, columns: Int, rows: Int) -> CGSize {
        CGSize(
            width: rect.width / CGFloat(max(1, columns)),
            height: rect.height / CGFloat(max(1, rows)))
    }

    static func rect(
        column: Int, row: Int, in rect: CGRect, columns: Int, rows: Int
    ) -> CGRect {
        let size = cellSize(rect: rect, columns: columns, rows: rows)
        return CGRect(
            x: rect.minX + CGFloat(column) * size.width,
            y: rect.minY + CGFloat(row) * size.height,
            width: size.width, height: size.height)
    }

    /// The plan fraction at the centre of a cell, in the same top-left
    /// convention as the survey's normalized coordinates.
    static func center(column: Int, row: Int, columns: Int, rows: Int) -> (x: Double, y: Double) {
        (
            x: (Double(column) + 0.5) / Double(max(1, columns)),
            y: (Double(row) + 0.5) / Double(max(1, rows))
        )
    }
}
