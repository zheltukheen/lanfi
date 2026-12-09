import Foundation

/// A named area inside one floor: a room, a department, a meeting area. A zone
/// carries no attenuation — walls and rooms give the signal model its loss. A
/// zone only names part of the plan, so a handover document can say "Reception
/// passes, the east office does not" instead of one number for the whole floor.
struct SurveyZone: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var points: [SurveyPoint]

    static func new(name: String, points: [SurveyPoint]) -> SurveyZone {
        SurveyZone(id: UUID(), name: name, points: points)
    }

    /// Ray casting, the same rule as a cutout: a point exactly on an edge may
    /// land either way.
    func contains(x: Double, y: Double) -> Bool {
        guard points.count >= 3 else { return false }
        var inside = false
        var previous = points[points.count - 1]
        for point in points {
            let intersects =
                (point.y > y) != (previous.y > y)
                && x < (previous.x - point.x) * (y - point.y) / (previous.y - point.y) + point.x
            if intersects { inside.toggle() }
            previous = point
        }
        return inside
    }

    /// Shoelace area in square metres. Zero for fewer than three corners.
    func areaSquareMeters(planWidthMeters: Double, planHeightMeters: Double) -> Double {
        guard points.count >= 3 else { return 0 }
        var sum = 0.0
        for index in points.indices {
            let current = points[index]
            let next = points[(index + 1) % points.count]
            sum += current.x * next.y - next.x * current.y
        }
        return abs(sum) / 2 * planWidthMeters * planHeightMeters
    }
}

/// One zone's measured result. Built from the walk points inside the zone, so
/// the verdict cannot disagree with the points the user can see there.
struct SurveyZoneSummary: Equatable, Identifiable, Sendable {
    let zoneID: UUID
    let name: String
    let sampleCount: Int
    let averageRSSI: Int?
    let weakestRSSI: Int?
    let failingCount: Int
    let requirementEnabled: Bool
    let areaSquareMeters: Double

    var id: UUID { zoneID }
    var hasData: Bool { sampleCount > 0 }

    /// Nil when the zone was not judged: no requirement, or no points in it.
    var isPassing: Bool? {
        guard requirementEnabled, hasData else { return nil }
        return failingCount == 0
    }

    /// "−64 dBm average · 27 m² · pass"
    var detail: String {
        guard let averageRSSI else { return String(localized: "No points") }
        var parts = [
            String(format: String(localized: "%lld dBm average"), averageRSSI),
            String(format: "%.0f m²", areaSquareMeters),
        ]
        switch isPassing {
        case .some(true): parts.append(String(localized: "Pass"))
        case .some(false):
            parts.append(
                String(format: String(localized: "%lld failing"), failingCount))
        case .none: break
        }
        return parts.joined(separator: " · ")
    }
}

enum SurveyZoneReport {
    static func summaries(project: SurveyProject) -> [SurveyZoneSummary] {
        guard !project.zones.isEmpty else { return [] }
        let meters = project.planMeters(imageAspectRatio: nil)
        return project.zones.map { zone in
            let inside = project.samples.filter { zone.contains(x: $0.x, y: $0.y) }
            let values = inside.map(\.rssi)
            let failing =
                project.requirement.isEnabled
                ? inside.filter { SurveyValidator.judge($0, requirement: project.requirement).isFailure }
                    .count
                : 0
            return SurveyZoneSummary(
                zoneID: zone.id,
                name: zone.name,
                sampleCount: inside.count,
                averageRSSI: values.isEmpty
                    ? nil
                    : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()),
                weakestRSSI: values.min(),
                failingCount: failing,
                requirementEnabled: project.requirement.isEnabled,
                areaSquareMeters: zone.areaSquareMeters(
                    planWidthMeters: meters.width, planHeightMeters: meters.height))
        }
    }

    /// How many zones pass, for a one-line report verdict. A zone without
    /// points counts as not passing: silence is not a pass.
    static func passingCount(project: SurveyProject) -> (passing: Int, total: Int) {
        let summaries = summaries(project: project)
        return (summaries.filter { $0.isPassing == true }.count, summaries.count)
    }
}
