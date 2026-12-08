import Foundation

/// A named copy of a survey's overlays, the equivalent of NetSpot's zone
/// variations: "before the AP moved", "after the channel change". The floor
/// plan image stays with the project; a snapshot carries the measurements and
/// the drawn structure that sit on top of it.
struct SurveySnapshot: Codable, Identifiable, Equatable, Sendable {
    static let maximumCount = 50

    let id: UUID
    var name: String
    var savedAt: Date
    var project: SurveyProject

    init(
        id: UUID = UUID(), name: String, savedAt: Date = Date(),
        project: SurveyProject
    ) {
        self.id = id
        self.name = name
        self.savedAt = savedAt
        self.project = project
    }

    var summary: String {
        SurveySnapshotSummary(project: project).line
    }

    /// Restores the snapshot into an existing project, keeping its identity,
    /// floor and imported plan. The overlays are what a variation compares.
    func applying(to current: SurveyProject) -> SurveyProject {
        var restored = current
        restored.samples = project.samples
        restored.walls = project.walls
        restored.obstacles = project.obstacles
        restored.accessPoints = project.accessPoints
        restored.cutouts = project.cutouts
        restored.requirement = project.requirement
        restored.planWidthMeters = project.planWidthMeters
        restored.planHeightMeters = project.planHeightMeters
        restored.updatedAt = Date()
        return restored
    }
}

/// The numbers a snapshot list shows, and the deltas against the current
/// project. Pure, so the list does not need to open a snapshot to rank it.
struct SurveySnapshotSummary: Equatable, Sendable {
    let sampleCount: Int
    let averageRSSI: Int?
    let wallCount: Int
    let accessPointCount: Int
    let passing: Bool?

    init(project: SurveyProject) {
        sampleCount = project.samples.count
        let values = project.samples.map(\.rssi)
        averageRSSI =
            values.isEmpty
            ? nil
            : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        wallCount = project.walls.count
        accessPointCount = project.accessPoints.count
        passing =
            SurveyValidator.evaluate(
                samples: project.samples, requirement: project.requirement
            )?.isPassing
    }

    var line: String {
        var parts = [
            String(format: String(localized: "%lld points"), sampleCount),
            String(format: String(localized: "%lld walls"), wallCount),
            String(format: String(localized: "%lld APs"), accessPointCount),
        ]
        if let averageRSSI {
            parts.append(String(format: String(localized: "%lld dBm average"), averageRSSI))
        }
        if let passing {
            parts.append(passing ? String(localized: "passes") : String(localized: "fails"))
        }
        return parts.joined(separator: " · ")
    }

    /// Signed deltas from the current project, for the comparison row.
    static func deltas(
        snapshot: SurveySnapshotSummary, current: SurveySnapshotSummary
    ) -> [String] {
        func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }
        var parts: [String] = []
        if snapshot.sampleCount != current.sampleCount {
            parts.append(
                String(
                    format: String(localized: "%@ points"),
                    signed(snapshot.sampleCount - current.sampleCount)))
        }
        if let snapshotAverage = snapshot.averageRSSI,
            let currentAverage = current.averageRSSI,
            snapshotAverage != currentAverage
        {
            parts.append(
                String(
                    format: String(localized: "%@ dBm"),
                    signed(snapshotAverage - currentAverage)))
        }
        if snapshot.wallCount != current.wallCount {
            parts.append(
                String(
                    format: String(localized: "%@ walls"),
                    signed(snapshot.wallCount - current.wallCount)))
        }
        if snapshot.accessPointCount != current.accessPointCount {
            parts.append(
                String(
                    format: String(localized: "%@ APs"),
                    signed(snapshot.accessPointCount - current.accessPointCount)))
        }
        return parts
    }
}
