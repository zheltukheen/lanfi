import Foundation

struct SurveySample: Codable, Identifiable, Equatable {
    let id: UUID
    let x: Double
    let y: Double
    let rssi: Int
    let ssid: String
    let bssid: String
    let recordedAt: Date
    /// Optional GPS position for map-tagged walks (P1.9).
    var latitude: Double? = nil
    var longitude: Double? = nil
    /// Optional on-demand throughput measurement taken at this point. Absent
    /// for points recorded before measurement existed and for points the user
    /// did not measure, so a walk can stay fast.
    var downloadMbps: Double? = nil
    var latencyMilliseconds: Double? = nil
    var measuredAt: Date? = nil
    /// G9: the band the point was recorded on, so a per-band RSSI floor can
    /// apply. Optional because older walks did not store it.
    var band: WiFiBand? = nil
    /// G7: the BSSID advertised only 802.11b basic rates when the point was
    /// taken. Optional so older walks decode and an unknown stays unknown.
    var legacyOnly: Bool? = nil
    /// G9: the noise floor at capture time, so an SNR floor can be judged
    /// without inventing a value for older points.
    var noiseDbm: Int? = nil
    /// The 802.11 generation the serving radio advertised at capture time.
    /// Optional because older walks did not store it.
    var generation: WiFiStandard? = nil
    /// Upload rate from the same networkQuality run as `downloadMbps`.
    var uploadMbps: Double? = nil
    /// networkQuality's round trips per minute at that point.
    var responsiveness: Double? = nil
    /// Mean absolute RTT difference from five gateway pings taken with the
    /// same measure action.
    var jitterMilliseconds: Double? = nil
    /// The connected interface's transmit rate when the point was taken.
    var txRateMbps: Double? = nil
    /// Other BSSIDs the scan heard at or above -70 dBm at this point.
    var neighborCount: Int? = nil
}

struct SurveyPoint: Codable, Equatable {
    var x: Double
    var y: Double
}

struct SurveyObstacle: Codable, Identifiable, Equatable {
    let id: UUID
    var points: [SurveyPoint]
    var attenuationDb: Double

    static func new(points: [SurveyPoint], attenuationDb: Double = 8) -> SurveyObstacle {
        SurveyObstacle(id: UUID(), points: points, attenuationDb: attenuationDb)
    }
}

/// Wall presets keep the loss realistic without asking for a dB value while
/// drawing. The material is optional so older survey files still decode.
enum SurveyWallMaterial: String, CaseIterable, Identifiable, Codable {
    case drywall
    case wood
    case glass
    case brick
    case concrete
    case metal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .drywall: return String(localized: "Drywall")
        case .wood: return String(localized: "Wood")
        case .glass: return String(localized: "Glass")
        case .brick: return String(localized: "Brick")
        case .concrete: return String(localized: "Concrete")
        case .metal: return String(localized: "Metal")
        }
    }

    /// Typical 5 GHz attenuation, rounded to the values survey tools use.
    var attenuationDb: Double {
        switch self {
        case .drywall: return 3
        case .wood: return 4
        case .glass: return 6
        case .brick: return 10
        case .concrete: return 15
        case .metal: return 25
        }
    }
}

struct SurveyWall: Codable, Identifiable, Equatable {
    let id: UUID
    var x1: Double
    var y1: Double
    var x2: Double
    var y2: Double
    var attenuationDb: Double
    /// Material chosen when the wall was drawn; nil for files from before the
    /// presets existed or for a custom attenuation.
    var material: SurveyWallMaterial? = nil

    static func new(
        x1: Double, y1: Double, x2: Double, y2: Double, material: SurveyWallMaterial? = nil
    ) -> SurveyWall {
        SurveyWall(
            id: UUID(), x1: x1, y1: y1, x2: x2, y2: y2,
            attenuationDb: material?.attenuationDb ?? 8, material: material)
    }
}

/// Region with no coverage (outside the building, a lift shaft, a sealed void).
/// Predictions and measured heatmaps leave it empty instead of inventing signal.
struct SurveyCutout: Codable, Identifiable, Equatable {
    let id: UUID
    var points: [SurveyPoint]

    static func new(points: [SurveyPoint]) -> SurveyCutout {
        SurveyCutout(id: UUID(), points: points)
    }

    /// Ray casting; points exactly on an edge may land either way, which is
    /// fine for a coverage mask.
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
}

struct SurveyProject: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var imageFileName: String?
    var samples: [SurveySample]
    var walls: [SurveyWall]
    var obstacles: [SurveyObstacle]
    var accessPoints: [SurveyAccessPoint]
    /// No-coverage regions. Optional in the initializer so old projects decode.
    var cutouts: [SurveyCutout] = []
    var floorLevel: Int
    var floorHeightMeters: Double
    var planWidthMeters: Double?
    /// Height of a hand-drawn (image-less) plan in metres. Optional so survey
    /// files written before blank plans still decode.
    var planHeightMeters: Double? = nil
    /// Imported or recorded GPS walk for the whole floor (P1.9).
    var gpsTrack: [GeoPoint]? = nil
    /// Loss through the slab that separates this floor from the one below, in
    /// dB. Optional: older files, and floors nobody set, fall back to the
    /// multi-floor view's own value.
    var slabAttenuationDb: Double? = nil
    var reportTitle: String?
    var clientName: String?
    var reportNotes: String?
    /// G9 pass/fail profile. Off by default so a report never invents a
    /// requirement; older files decode to `.off`.
    var requirement: SurveyRequirement = .off
    var updatedAt: Date

    /// Plan size in metres used by the heat and the predictive model. One
    /// rule for the screen, the report and the exports: the stored width,
    /// then a stored height, then the floor plan image's aspect, then a 12 m
    /// default footprint. Before this, the screen assumed 12 m while the PDF
    /// assumed 30, so the same project predicted different coverage.
    func planMeters(
        fallbackWidth: Double = 12, imageAspectRatio: Double? = nil
    ) -> (width: Double, height: Double) {
        let width = planWidthMeters ?? fallbackWidth
        if let planHeightMeters { return (width, planHeightMeters) }
        if let imageAspectRatio, imageAspectRatio > 0 {
            return (width, width * imageAspectRatio)
        }
        return (width, max(4, width * 0.7))
    }

    static func new(name: String = String(localized: "Untitled survey")) -> SurveyProject {
        SurveyProject(
            id: UUID(), name: name, imageFileName: nil, samples: [], walls: [],
            obstacles: [], accessPoints: [], floorLevel: 0, floorHeightMeters: 3.0, updatedAt: Date()
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, imageFileName, samples, walls, obstacles, accessPoints, cutouts, floorLevel,
            floorHeightMeters, planWidthMeters, planHeightMeters, gpsTrack, slabAttenuationDb
        case reportTitle, clientName, reportNotes, requirement, updatedAt
    }

    init(
        id: UUID,
        name: String,
        imageFileName: String?,
        samples: [SurveySample],
        walls: [SurveyWall] = [],
        obstacles: [SurveyObstacle] = [],
        accessPoints: [SurveyAccessPoint] = [],
        cutouts: [SurveyCutout] = [],
        floorLevel: Int = 0,
        floorHeightMeters: Double = 3.0,
        planWidthMeters: Double? = nil,
        planHeightMeters: Double? = nil,
        gpsTrack: [GeoPoint]? = nil,
        slabAttenuationDb: Double? = nil,
        reportTitle: String? = nil,
        clientName: String? = nil,
        reportNotes: String? = nil,
        requirement: SurveyRequirement = .off,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.imageFileName = imageFileName
        self.samples = samples
        self.walls = walls
        self.obstacles = obstacles
        self.accessPoints = accessPoints
        self.cutouts = cutouts
        self.floorLevel = floorLevel
        self.floorHeightMeters = floorHeightMeters
        self.planWidthMeters = planWidthMeters
        self.planHeightMeters = planHeightMeters
        self.gpsTrack = gpsTrack
        self.slabAttenuationDb = slabAttenuationDb
        self.reportTitle = reportTitle
        self.clientName = clientName
        self.reportNotes = reportNotes
        self.requirement = requirement
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        imageFileName = try container.decodeIfPresent(String.self, forKey: .imageFileName)
        samples = try container.decodeIfPresent([SurveySample].self, forKey: .samples) ?? []
        walls = try container.decodeIfPresent([SurveyWall].self, forKey: .walls) ?? []
        obstacles = try container.decodeIfPresent([SurveyObstacle].self, forKey: .obstacles) ?? []
        accessPoints = try container.decodeIfPresent([SurveyAccessPoint].self, forKey: .accessPoints) ?? []
        cutouts = try container.decodeIfPresent([SurveyCutout].self, forKey: .cutouts) ?? []
        floorLevel = try container.decodeIfPresent(Int.self, forKey: .floorLevel) ?? 0
        floorHeightMeters = try container.decodeIfPresent(Double.self, forKey: .floorHeightMeters) ?? 3.0
        planWidthMeters = try container.decodeIfPresent(Double.self, forKey: .planWidthMeters)
        planHeightMeters = try container.decodeIfPresent(Double.self, forKey: .planHeightMeters)
        gpsTrack = try container.decodeIfPresent([GeoPoint].self, forKey: .gpsTrack)
        slabAttenuationDb = try container.decodeIfPresent(Double.self, forKey: .slabAttenuationDb)
        reportTitle = try container.decodeIfPresent(String.self, forKey: .reportTitle)
        clientName = try container.decodeIfPresent(String.self, forKey: .clientName)
        reportNotes = try container.decodeIfPresent(String.self, forKey: .reportNotes)
        requirement =
            try container.decodeIfPresent(SurveyRequirement.self, forKey: .requirement) ?? .off
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

final class SurveyStore {
    private let directory: URL

    init(directory: URL? = nil) {
        self.directory = LanFiPaths.support(subdirectory: "Surveys", override: directory)
    }

    func latestProject() -> SurveyProject? {
        projects().first
    }

    func projects() -> [SurveyProject] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var projects: [SurveyProject] = []
        while let url = enumerator?.nextObject() as? URL {
            guard url.lastPathComponent == "survey.json",
                let data = try? Data(contentsOf: url),
                let project = try? decoder.decode(SurveyProject.self, from: data)
            else { continue }
            projects.append(project)
        }
        return projects.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ project: SurveyProject, imageData: Data?) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        guard let data = try? encoder.encode(project) else { return }
        try? FileManager.default.createDirectory(at: projectDirectory(project), withIntermediateDirectories: true)
        try? data.write(to: projectDirectory(project).appendingPathComponent("survey.json"), options: .atomic)
        if let imageData, let name = project.imageFileName {
            try? imageData.write(to: projectDirectory(project).appendingPathComponent(name), options: .atomic)
        }
    }

    func imageData(for project: SurveyProject) -> Data? {
        guard let name = project.imageFileName else { return nil }
        return try? Data(contentsOf: projectDirectory(project).appendingPathComponent(name))
    }

    private func projectDirectory(_ project: SurveyProject) -> URL {
        directory.appendingPathComponent(project.id.uuidString, isDirectory: true)
    }
}
