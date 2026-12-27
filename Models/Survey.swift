import Foundation
import LanFiCore

struct SurveyNetworkSelection {
    let id: String
    let ssid: String
    let bssid: String

    init(_ network: NetworkModel) {
        id = network.id
        ssid = network.ssid
        bssid = network.bssid
    }

    func observation(in networks: [NetworkModel]) -> NetworkModel? {
        networks.first { $0.id == id && $0.bssid == bssid && $0.ssid == ssid }
    }

    func matches(_ sample: SurveySample) -> Bool {
        sample.bssid == bssid && sample.ssid == ssid
    }
}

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
    /// The strongest other BSSID heard at this point — NetSpot's secondary
    /// signal level. Nil when the scan saw only the serving radio.
    var secondarySignalDbm: Int? = nil
    /// Packet loss from the five gateway pings taken with the measure action.
    /// Nil for points recorded without a measurement.
    var lossPercent: Double? = nil
    /// The channel the serving radio used at this point, so a report can group
    /// points per channel. Nil for walks recorded before it was stored.
    var channel: Int? = nil
    /// Other BSSIDs the scan heard on that same channel, at or above the
    /// co-channel threshold. That overlap, not the raw level, is what makes a
    /// strong signal slow. Nil for walks recorded before it was stored.
    var coChannelNeighbors: Int? = nil
    /// Estimated airtime load on the serving channel at this point, in percent,
    /// from the neighbours the scan heard there. Nil for walks recorded before
    /// it was stored, and when the channel was unknown.
    var channelUtilization: Int? = nil
    /// Network, radio and gateway context captured before the point was
    /// measured. Optional so older surveys decode without it.
    var measurementContext: SurveyMeasurementContext? = nil
}

/// The link a point measurement was taken on. A result is attached only when
/// the same AP, interface and gateway are present before and after the run.
struct SurveyMeasurementContext: Codable, Equatable, Sendable {
    var interfaceName: String?
    var ssid: String
    var bssid: String?
    var band: WiFiBand?
    var channel: Int?
    var gateway: String?
    var capturedAt: Date

    var hasNetworkIdentity: Bool {
        !ssid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(bssid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func matchesNetwork(_ other: SurveyMeasurementContext) -> Bool {
        if let a = nonEmpty(bssid), let b = nonEmpty(other.bssid) {
            guard a.caseInsensitiveCompare(b) == .orderedSame else { return false }
        } else if let a = nonEmpty(ssid), let b = nonEmpty(other.ssid) {
            guard a.caseInsensitiveCompare(b) == .orderedSame else { return false }
        } else {
            return false
        }
        if let a = normalisedInterface(interfaceName), let b = normalisedInterface(other.interfaceName),
            a != b
        {
            return false
        }
        if let a = band, a != .unknown, let b = other.band, b != .unknown, a != b { return false }
        if let a = channel, a > 0, let b = other.channel, b > 0, a != b { return false }
        return true
    }

    func matchesGateway(_ other: SurveyMeasurementContext) -> Bool {
        normalisedGateway(gateway) == normalisedGateway(other.gateway)
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private func normalisedInterface(_ value: String?) -> String? {
        nonEmpty(value)?.lowercased()
    }

    private func normalisedGateway(_ value: String?) -> String {
        nonEmpty(value)?.lowercased() ?? ""
    }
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
    /// Named areas of this floor, for the per-zone verdict.
    var zones: [SurveyZone] = []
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
    /// The named slab material, so the UI shows "Concrete" instead of a bare
    /// number. Optional: a custom dB value, and every file written before
    /// materials existed, leaves it nil.
    var slabMaterial: SurveySlabMaterial? = nil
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
        case id, name, imageFileName, samples, walls, obstacles, accessPoints, cutouts, zones,
            floorLevel, floorHeightMeters, planWidthMeters, planHeightMeters, gpsTrack,
            slabAttenuationDb, slabMaterial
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
        zones: [SurveyZone] = [],
        floorLevel: Int = 0,
        floorHeightMeters: Double = 3.0,
        planWidthMeters: Double? = nil,
        planHeightMeters: Double? = nil,
        gpsTrack: [GeoPoint]? = nil,
        slabAttenuationDb: Double? = nil,
        slabMaterial: SurveySlabMaterial? = nil,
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
        self.zones = zones
        self.floorLevel = floorLevel
        self.floorHeightMeters = floorHeightMeters
        self.planWidthMeters = planWidthMeters
        self.planHeightMeters = planHeightMeters
        self.gpsTrack = gpsTrack
        self.slabAttenuationDb = slabAttenuationDb
        self.slabMaterial = slabMaterial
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
        zones = try container.decodeIfPresent([SurveyZone].self, forKey: .zones) ?? []
        floorLevel = try container.decodeIfPresent(Int.self, forKey: .floorLevel) ?? 0
        floorHeightMeters = try container.decodeIfPresent(Double.self, forKey: .floorHeightMeters) ?? 3.0
        planWidthMeters = try container.decodeIfPresent(Double.self, forKey: .planWidthMeters)
        planHeightMeters = try container.decodeIfPresent(Double.self, forKey: .planHeightMeters)
        gpsTrack = try container.decodeIfPresent([GeoPoint].self, forKey: .gpsTrack)
        slabAttenuationDb = try container.decodeIfPresent(Double.self, forKey: .slabAttenuationDb)
        slabMaterial = try container.decodeIfPresent(SurveySlabMaterial.self, forKey: .slabMaterial)
        reportTitle = try container.decodeIfPresent(String.self, forKey: .reportTitle)
        clientName = try container.decodeIfPresent(String.self, forKey: .clientName)
        reportNotes = try container.decodeIfPresent(String.self, forKey: .reportNotes)
        requirement =
            try container.decodeIfPresent(SurveyRequirement.self, forKey: .requirement) ?? .off
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

enum SurveyImageState: Equatable {
    case none
    case missing(String)
    case present(Data)
}

enum SurveyStoreError: LocalizedError, Equatable {
    case invalidImageName(String)
    case missingImageName

    var errorDescription: String? {
        switch self {
        case .invalidImageName(let name):
            return String(localized: "Invalid floor plan file name: \(name)")
        case .missingImageName:
            return String(localized: "The floor plan image has no file name.")
        }
    }
}

/// Keeps the in-memory floor list in step with one saved floor without a full
/// directory scan after every point edit.
struct SurveyCatalog: Equatable {
    private(set) var projects: [SurveyProject]

    init(projects: [SurveyProject] = []) {
        self.projects = projects.sorted { $0.updatedAt > $1.updatedAt }
    }

    mutating func upsert(_ project: SurveyProject) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.append(project)
        }
        projects.sort { $0.updatedAt > $1.updatedAt }
    }
}

final class SurveyStore {
    struct Hooks {
        var beforeImageWrite: (() throws -> Void)?
        var beforeJSONCommit: (() throws -> Void)?
        var onProjectsRead: (() -> Void)?
    }

    private let directory: URL
    private let hooks: Hooks

    init(directory: URL? = nil, hooks: Hooks = Hooks()) {
        self.directory = LanFiPaths.support(subdirectory: "Surveys", override: directory)
        self.hooks = hooks
    }

    func latestProject() -> SurveyProject? {
        projects().first
    }

    func projects() -> [SurveyProject] {
        hooks.onProjectsRead?()
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var projects: [SurveyProject] = []
        while let url = enumerator?.nextObject() as? URL {
            guard url.lastPathComponent == "survey.json",
                let project = (try? file(at: url).read()) ?? nil
            else { continue }
            projects.append(project)
        }
        return projects.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Stores a fresh image under its own name first, then atomically publishes
    /// `survey.json` that points at it. On any failure the previous image and
    /// JSON remain the readable pair; a staged image is removed.
    @discardableResult
    func save(
        _ project: SurveyProject, imageData: Data?,
        preservingImageNames: Set<String> = []
    ) throws -> SurveyProject {
        let folder = projectDirectory(project)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        if let name = project.imageFileName {
            guard isSingleFileName(name) else { throw SurveyStoreError.invalidImageName(name) }
        }

        let candidate = project
        let jsonFile = file(at: folder.appendingPathComponent("survey.json"))
        let jsonData = try jsonFile.encodedData(for: candidate)

        var stagedImageName: String?
        var stagedImageWasNew = false
        if let imageData {
            guard let name = project.imageFileName else { throw SurveyStoreError.missingImageName }
            try hooks.beforeImageWrite?()
            let target = folder.appendingPathComponent(name)
            stagedImageWasNew = !FileManager.default.fileExists(atPath: target.path)
            try imageData.write(to: target, options: .atomic)
            stagedImageName = name
        }
        do {
            try hooks.beforeJSONCommit?()
            try jsonData.write(to: folder.appendingPathComponent("survey.json"), options: .atomic)
        } catch {
            if let stagedImageName, stagedImageWasNew {
                try? FileManager.default.removeItem(
                    at: folder.appendingPathComponent(stagedImageName))
            }
            throw error
        }
        cleanupUnreferencedImages(
            in: folder, projectID: project.id,
            keeping: Set([project.imageFileName].compactMap { $0 }).union(preservingImageNames))
        return candidate
    }

    /// A fresh, owned name for every new floor plan image. The project id keeps
    /// the ownership check local to one folder.
    func newImageFileName(for projectID: UUID) -> String {
        "floorplan-\(projectID.uuidString)-\(UUID().uuidString).png"
    }

    func imageData(for project: SurveyProject) -> Data? {
        guard case .present(let data) = imageState(for: project) else { return nil }
        return data
    }

    func imageState(for project: SurveyProject) -> SurveyImageState {
        guard let name = project.imageFileName else { return .none }
        guard isSingleFileName(name),
            let data = try? Data(contentsOf: projectDirectory(project).appendingPathComponent(name))
        else { return .missing(name) }
        return .present(data)
    }

    private func projectDirectory(_ project: SurveyProject) -> URL {
        directory.appendingPathComponent(project.id.uuidString, isDirectory: true)
    }

    private func file(at url: URL) -> LocalJSONFile<SurveyProject> {
        LocalJSONFile(url: url, dates: .millisecondsSince1970, pretty: true, version: 1)
    }

    private func isSingleFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains(":")
            && name != "." && name != ".."
    }

    private func cleanupUnreferencedImages(
        in folder: URL, projectID: UUID, keeping: Set<String>
    ) {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        else { return }
        let ownedPrefix = "floorplan-\(projectID.uuidString)-"
        let legacyOwned = "floorplan-\(projectID.uuidString).png"
        for url in files {
            let name = url.lastPathComponent
            guard name != "survey.json", !keeping.contains(name) else { continue }
            let owned = (name.hasPrefix(ownedPrefix) && name.hasSuffix(".png")) || name == legacyOwned
            guard owned else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}
