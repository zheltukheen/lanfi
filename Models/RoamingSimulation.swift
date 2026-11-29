import Foundation

/// G13: a warning-level roaming simulation over a survey walk. It predicts each
/// placed AP's level at every recorded point, lets a virtual client roam only
/// when a better AP wins by the hysteresis, and counts the roams and the points
/// where that rule leaves the client stuck on a weak AP. It is not a
/// device-specific simulation and says so.
struct RoamingSimulation: Equatable {
    struct Step: Equatable {
        let sampleID: UUID
        let servingAccessPointID: UUID?
        let servingRSSI: Int?
        let bestAccessPointID: UUID?
        let bestRSSI: Int?
    }

    let steps: [Step]
    let roams: Int
    let stickyPoints: Int
    let weakPoints: Int
    let hysteresisDb: Double
    let weakThresholdDbm: Int

    var hasData: Bool { !steps.isEmpty }

    var summary: String {
        String(
            format: String(localized: "%lld roams · %lld sticky points · %lld weak points"),
            roams, stickyPoints, weakPoints)
    }
}

enum RoamingSimulator {
    /// Samples are walked in time order, so a gap in recording does not turn
    /// into a roam. Only placed APs are considered; measured BSSIDs are not the
    /// planner's model.
    static func simulate(
        project: SurveyProject, hysteresisDb: Double = 5, weakThresholdDbm: Int = -70,
        stickyMarginDb: Int = 8
    ) -> RoamingSimulation? {
        guard !project.accessPoints.isEmpty else { return nil }
        let samples = project.samples.sorted { $0.recordedAt < $1.recordedAt }
        guard !samples.isEmpty else { return nil }
        let height = project.planHeightMeters ?? project.planWidthMeters ?? 30
        let width = project.planWidthMeters ?? 30

        var steps: [RoamingSimulation.Step] = []
        var roams = 0
        var sticky = 0
        var weak = 0
        var serving: SurveyPredictor.Prediction?

        for sample in samples {
            let predictions = SurveyPredictor.predictions(
                x: sample.x, y: sample.y, accessPoints: project.accessPoints,
                walls: project.walls, obstacles: project.obstacles,
                planWidthMeters: width, planHeightMeters: height,
                cutouts: project.cutouts
            ).sorted { $0.rssi > $1.rssi }
            let best = predictions.first
            if serving == nil { serving = best }
            if let candidate = best, let current = serving,
                candidate.accessPoint.id != current.accessPoint.id,
                candidate.rssi
                    >= (predictions.first { $0.accessPoint.id == current.accessPoint.id }?.rssi ?? current.rssi)
                    + Int(hysteresisDb.rounded())
            {
                serving = candidate
                roams += 1
            } else if let candidate = best, let current = serving,
                candidate.accessPoint.id != current.accessPoint.id,
                let currentRSSI = predictions.first(where: { $0.accessPoint.id == current.accessPoint.id })?.rssi,
                currentRSSI < weakThresholdDbm, candidate.rssi >= currentRSSI + stickyMarginDb
            {
                sticky += 1
            }
            let servingRSSI = predictions.first { $0.accessPoint.id == serving?.accessPoint.id }?.rssi
            if let best, best.rssi < weakThresholdDbm {
                weak += 1
            }
            steps.append(
                RoamingSimulation.Step(
                    sampleID: sample.id,
                    servingAccessPointID: serving?.accessPoint.id,
                    servingRSSI: servingRSSI,
                    bestAccessPointID: best?.accessPoint.id,
                    bestRSSI: best?.rssi))
        }
        return RoamingSimulation(
            steps: steps, roams: roams, stickyPoints: sticky, weakPoints: weak,
            hysteresisDb: hysteresisDb, weakThresholdDbm: weakThresholdDbm)
    }
}
