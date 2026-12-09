import Foundation

/// One placed AP's share of the predicted plan, for the AP-by-AP report. The
/// map answers "how strong is the signal here"; this answers "which radio
/// covers which part of the floor and how well", which is the question a
/// handover document has to answer per access point.
struct SurveyAPSummary: Equatable, Identifiable, Sendable {
    let accessPointID: UUID
    let name: String
    let band: String
    let channel: Int
    let txPowerDbm: Double
    /// Cells where this AP is the strongest radio and reaches the threshold.
    let servedCells: Int
    /// Cells inside the plan and outside every cutout.
    let totalCells: Int
    /// Mean predicted level over the cells this AP serves.
    let averageRSSI: Int?

    var id: UUID { accessPointID }

    var coverageShare: Double {
        totalCells == 0 ? 0 : Double(servedCells) / Double(totalCells)
    }

    /// "38 %" — the share of the plan this AP wins.
    var coverageText: String {
        String(format: "%.0f %%", coverageShare * 100)
    }

    var averageText: String {
        guard let averageRSSI else { return "—" }
        return "\(averageRSSI) dBm"
    }

    var txPowerText: String {
        String(format: "%.0f dBm", txPowerDbm)
    }
}

enum SurveyAPReport {
    /// 40 × 40 cells keeps the table honest without walking every pixel: the
    /// shares change by less than a percent above this.
    static let gridSide = 40

    /// Every placed AP with its share of the plan. An AP that never wins a cell
    /// at or above the threshold still appears, with zero coverage, because a
    /// missing row would hide a misplaced radio.
    static func summaries(
        project: SurveyProject,
        thresholdDbm: Int = SurveyHeatLayer.apCountThresholdDbm
    ) -> [SurveyAPSummary] {
        guard !project.accessPoints.isEmpty else { return [] }
        let meters = project.planMeters(imageAspectRatio: nil)
        let calibration = SurveyCalibrationCalculator.compute(project: project)?.offsetDb ?? 0
        var served: [UUID: Int] = [:]
        var rssiSum: [UUID: Int] = [:]
        var totalCells = 0

        for row in 0..<gridSide {
            let ny = (Double(row) + 0.5) / Double(gridSide)
            for column in 0..<gridSide {
                let nx = (Double(column) + 0.5) / Double(gridSide)
                guard !project.cutouts.contains(where: { $0.contains(x: nx, y: ny) })
                else { continue }
                let predictions = SurveyPredictor.predictions(
                    x: nx, y: ny, accessPoints: project.accessPoints,
                    walls: project.walls, obstacles: project.obstacles,
                    planWidthMeters: meters.width, planHeightMeters: meters.height,
                    calibrationDb: calibration, cutouts: project.cutouts)
                guard let winner = predictions.max(by: { $0.rssi < $1.rssi }) else { continue }
                totalCells += 1
                guard winner.rssi >= thresholdDbm else { continue }
                served[winner.accessPoint.id, default: 0] += 1
                rssiSum[winner.accessPoint.id, default: 0] += winner.rssi
            }
        }

        return
            project.accessPoints
            .enumerated()
            .map { index, ap in
                let cells = served[ap.id] ?? 0
                let sum = rssiSum[ap.id] ?? 0
                return SurveyAPSummary(
                    accessPointID: ap.id,
                    name: ap.displayName(index: index),
                    band: ap.band,
                    channel: ap.channel,
                    txPowerDbm: ap.txPowerDbm,
                    servedCells: cells,
                    totalCells: totalCells,
                    averageRSSI: cells > 0
                        ? Int((Double(sum) / Double(cells)).rounded()) : nil)
            }
            .sorted { $0.servedCells > $1.servedCells }
    }
}
