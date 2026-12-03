import Foundation

/// One marker on the plan: either a single placed AP or several APs whose
/// distance on screen is too small to tell apart at the current zoom.
struct SurveyAPCluster: Equatable {
    let x: Double
    let y: Double
    let accessPoints: [SurveyAccessPoint]

    var count: Int { accessPoints.count }
}

/// Groups nearby placed APs the way NetSpot clusters map markers when zoomed
/// out. The plan is measured in metres, so the caller converts its on-screen
/// separation back into metres at the current zoom.
enum SurveyAPClusterer {
    static func clusters(
        _ accessPoints: [SurveyAccessPoint],
        separationMeters: Double,
        planWidthMeters: Double,
        planHeightMeters: Double
    ) -> [SurveyAPCluster] {
        guard !accessPoints.isEmpty else { return [] }
        let separation = max(0, separationMeters)
        var groups: [[SurveyAccessPoint]] = []
        for ap in accessPoints {
            var joined = false
            for index in groups.indices {
                if metres(groups[index], ap, planWidthMeters, planHeightMeters) <= separation {
                    groups[index].append(ap)
                    joined = true
                    break
                }
            }
            if !joined { groups.append([ap]) }
        }
        return groups.map { group in
            let x = group.map(\.x).reduce(0, +) / Double(group.count)
            let y = group.map(\.y).reduce(0, +) / Double(group.count)
            return SurveyAPCluster(x: x, y: y, accessPoints: group)
        }
    }

    /// Distance from the group's centroid to the candidate, in metres.
    private static func metres(
        _ group: [SurveyAccessPoint], _ ap: SurveyAccessPoint,
        _ planWidthMeters: Double, _ planHeightMeters: Double
    ) -> Double {
        let cx = group.map(\.x).reduce(0, +) / Double(group.count)
        let cy = group.map(\.y).reduce(0, +) / Double(group.count)
        let dx = (ap.x - cx) * planWidthMeters
        let dy = (ap.y - cy) * planHeightMeters
        return (dx * dx + dy * dy).squareRoot()
    }
}
