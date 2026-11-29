import Foundation

/// G13: places access points against the drawn walls instead of on a uniform
/// grid. Every round scores each candidate spot by how many floor cells it
/// brings to the target, keeps the best one, and stops when the floor passes or
/// the AP budget is spent. Furniture and interference are not modelled — the
/// result is a starting layout, not a survey.
struct SurveyPlacementRequest: Equatable {
    var widthMeters: Double = 20
    var heightMeters: Double = 12
    var walls: [SurveyWall] = []
    var obstacles: [SurveyObstacle] = []
    var cutouts: [SurveyCutout] = []
    var band: String = "5GHz"
    var channel: Int = 36
    var txPowerDbm: Double = 20
    var pattern: SurveyAntennaPattern = .omni
    var headingDegrees: Double = 0
    var targetRSSI: Int = -65
    var maximumAccessPoints: Int = 8
    var requiredCoveragePercent: Double = 90
    /// Candidate spots are the centres of this many cells.
    var candidateColumns: Int = 6
    var candidateRows: Int = 4
    /// The floor is scored on this many rows and columns of cells.
    var evaluationSteps: Int = 18
}

struct SurveyPlacementResult: Equatable {
    /// Normalised to the plan, ready for `SurveyViewModel.applyPlannedAccessPoints`.
    let accessPoints: [SurveyAccessPoint]
    let coveragePercent: Double
    let worstRSSI: Int?
    let isTargetMet: Bool
    let notes: [String]
}

enum SurveyPlacementOptimizer {
    static func optimise(_ request: SurveyPlacementRequest) -> SurveyPlacementResult {
        let cells = evaluationCells(request)
        guard !cells.isEmpty else {
            return SurveyPlacementResult(
                accessPoints: [], coveragePercent: 0, worstRSSI: nil, isTargetMet: false,
                notes: [String(localized: "The floor has no measurable area outside its cutouts.")])
        }

        let candidates = candidatePositions(request)
        let limit = max(1, request.maximumAccessPoints)
        var chosen: [SurveyAccessPoint] = []
        var bestCovered = coverage(cells: cells, accessPoints: chosen, request: request).covered

        while chosen.count < limit {
            if percent(covered: bestCovered, of: cells.count) >= request.requiredCoveragePercent {
                break
            }
            var picked: SurveyAccessPoint?
            var pickedCovered = bestCovered
            for position in candidates where !chosen.contains(where: { isSameSpot($0, position) }) {
                let candidate = accessPoint(at: position, request: request)
                let covered = coverage(
                    cells: cells, accessPoints: chosen + [candidate], request: request
                ).covered
                if covered > pickedCovered {
                    pickedCovered = covered
                    picked = candidate
                }
            }
            guard let picked else { break }
            chosen.append(picked)
            bestCovered = pickedCovered
        }

        let final = coverage(cells: cells, accessPoints: chosen, request: request)
        let coveragePercent = percent(covered: final.covered, of: cells.count)
        let met = coveragePercent >= request.requiredCoveragePercent

        var notes: [String] = []
        if met {
            notes.append(
                String(
                    format: String(
                        localized: "Placed %lld APs; the floor passes at %.0f%% of the target."),
                    chosen.count, coveragePercent))
        } else if chosen.count >= limit {
            notes.append(
                String(
                    format: String(localized: "Reached the AP limit at %.0f%% coverage."),
                    coveragePercent))
        } else {
            notes.append(
                String(
                    localized:
                        "No candidate spot improves coverage further; add walls or lower the target."
                ))
        }
        notes.append(
            String(
                localized:
                    "Walls, cutouts and antenna patterns are modelled; furniture and interference are not."
            ))

        return SurveyPlacementResult(
            accessPoints: chosen, coveragePercent: coveragePercent, worstRSSI: final.worst,
            isTargetMet: met, notes: notes)
    }

    // MARK: - Geometry

    private struct Cell {
        let x: Double
        let y: Double
    }

    private static func evaluationCells(_ request: SurveyPlacementRequest) -> [Cell] {
        let steps = max(4, request.evaluationSteps)
        var cells: [Cell] = []
        for row in 0..<steps {
            for column in 0..<steps {
                let x = (Double(column) + 0.5) / Double(steps)
                let y = (Double(row) + 0.5) / Double(steps)
                if request.cutouts.contains(where: { $0.contains(x: x, y: y) }) { continue }
                cells.append(Cell(x: x, y: y))
            }
        }
        return cells
    }

    private static func candidatePositions(_ request: SurveyPlacementRequest) -> [Cell] {
        let columns = max(1, request.candidateColumns)
        let rows = max(1, request.candidateRows)
        var positions: [Cell] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let x = (Double(column) + 0.5) / Double(columns)
                let y = (Double(row) + 0.5) / Double(rows)
                // An AP inside a cutout would be painted over a shaft or a
                // stairwell; skip it rather than predicting through the mask.
                if request.cutouts.contains(where: { $0.contains(x: x, y: y) }) { continue }
                // A spot exactly on a wall is a bad mounting point in its own
                // right, and the predictor treats a segment starting on a wall
                // as not crossing it, which would hand that AP free penetration.
                if request.walls.contains(where: { distance(from: x, y: y, to: $0) < 0.01 }) {
                    continue
                }
                positions.append(Cell(x: x, y: y))
            }
        }
        return positions
    }

    private static func accessPoint(at position: Cell, request: SurveyPlacementRequest)
        -> SurveyAccessPoint
    {
        SurveyAccessPoint.new(
            x: position.x, y: position.y, band: request.band, channel: request.channel,
            txPowerDbm: request.txPowerDbm, pattern: request.pattern,
            headingDegrees: request.headingDegrees)
    }

    /// Distance in normalised plan units from a point to a wall segment.
    private static func distance(from x: Double, y: Double, to wall: SurveyWall) -> Double {
        let dx = wall.x2 - wall.x1
        let dy = wall.y2 - wall.y1
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(x - wall.x1, y - wall.y1) }
        let t = max(0, min(1, ((x - wall.x1) * dx + (y - wall.y1) * dy) / lengthSquared))
        return hypot(x - (wall.x1 + t * dx), y - (wall.y1 + t * dy))
    }

    private static func isSameSpot(_ accessPoint: SurveyAccessPoint, _ position: Cell) -> Bool {
        accessPoint.x == position.x && accessPoint.y == position.y
    }

    private static func coverage(
        cells: [Cell], accessPoints: [SurveyAccessPoint], request: SurveyPlacementRequest
    ) -> (covered: Int, worst: Int?) {
        guard !accessPoints.isEmpty else { return (0, nil) }
        var covered = 0
        var worst: Int?
        for cell in cells {
            let predictions = SurveyPredictor.predictions(
                x: cell.x, y: cell.y, accessPoints: accessPoints,
                walls: request.walls, obstacles: request.obstacles,
                planWidthMeters: max(1, request.widthMeters),
                planHeightMeters: max(1, request.heightMeters))
            guard let best = predictions.map(\.rssi).max() else { continue }
            if best >= request.targetRSSI { covered += 1 }
            worst = min(worst ?? best, best)
        }
        return (covered, worst)
    }

    private static func percent(covered: Int, of total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(100, Double(covered) / Double(total) * 100)
    }
}
