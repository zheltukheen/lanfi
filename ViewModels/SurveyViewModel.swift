import AppKit
import CoreWLAN
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import LanFiCore

@MainActor
final class SurveyViewModel: ObservableObject {
    @Published private(set) var project: SurveyProject
    @Published private(set) var projects: [SurveyProject] = []
    @Published private(set) var floorPlanData: Data?
    @Published private(set) var snapshots: [SurveySnapshot] = []
    @Published var selectedNetwork: SurveyNetworkSelection?
    @Published var statusMessage: String = String(localized: "Import a floor plan, then click to record signal.")

    private let store: SurveyStore
    private let snapshotStore: SurveySnapshotStore
    private var pendingSave: DispatchWorkItem?
    private var saveFailed = false
    private var imageChanged = false
    /// Test seam for the Retry/Cancel prompt shown when leaving with a failed
    /// write. Production uses the modal alert below.
    var retryPrompt: ((String) -> Bool)?
    /// Test seams for the point measurement: real Wi-Fi/gateway context,
    /// networkQuality and the gateway ping.
    var measurementContextProvider: () async -> SurveyMeasurementContext = {
        await SurveyViewModel.currentMeasurementContext()
    }
    var throughputRunner: (Int) async throws -> ThroughputReport = { timeout in
        try await ThroughputTester.run(timeout: timeout)
    }
    var gatewayPingRunner: () async -> PingStatistics? = {
        await SurveyViewModel.gatewayPing()
    }

    init(store: SurveyStore = SurveyStore(), snapshotStore: SurveySnapshotStore = SurveySnapshotStore()) {
        self.store = store
        self.snapshotStore = snapshotStore
        let loaded = store.projects()
        projects = loaded
        snapshots = snapshotStore.load()
        if let latest = loaded.first {
            project = latest
            floorPlanData = store.imageData(for: latest)
            statusMessage = String(
                format: String(localized: "Loaded %@ · %lld points"), latest.name, latest.samples.count)
        } else {
            project = .new()
            projects = [project]
        }
    }

    // MARK: - Zone variations

    var currentSnapshotSummary: SurveySnapshotSummary {
        SurveySnapshotSummary(project: project)
    }

    @discardableResult
    func saveSnapshot(named name: String) -> Bool {
        guard flushPendingSave() else { return false }
        let previous = snapshots
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = SurveySnapshot(
            name: trimmed.isEmpty ? project.name : trimmed, project: project)
        snapshots.insert(snapshot, at: 0)
        if snapshots.count > SurveySnapshot.maximumCount {
            snapshots.removeLast(snapshots.count - SurveySnapshot.maximumCount)
        }
        guard persistSnapshots(previous) else { return false }
        statusMessage = String(
            format: String(localized: "Saved snapshot: %@"), snapshot.name)
        return true
    }

    func restore(_ snapshot: SurveySnapshot) {
        guard snapshot.project.id == project.id, flushPendingSave() else { return }
        let previous = project
        project = snapshot.applying(to: project)
        guard save() else {
            project = previous
            return
        }
        statusMessage = String(
            format: String(localized: "Restored snapshot: %@"), snapshot.name)
    }

    func deleteSnapshot(id: UUID) {
        let previous = snapshots
        snapshots.removeAll { $0.id == id }
        _ = persistSnapshots(previous)
    }

    private func persistSnapshots(_ previous: [SurveySnapshot]) -> Bool {
        #if DEBUG
            if DemoData.isEnabled { return true }
        #endif
        do {
            try snapshotStore.save(snapshots)
            return true
        } catch {
            snapshots = previous
            statusMessage = String(localized: "Could not save the snapshot")
            return false
        }
    }

    var floorPlanImage: NSImage? {
        floorPlanData.flatMap(NSImage.init(data:))
    }

    /// A survey is placeable when it has an imported image or a hand-drawn plan.
    var hasPlan: Bool { floorPlanImage != nil || project.planWidthMeters != nil }

    @Published private(set) var isMeasuringPoint = false

    var samples: [SurveySample] { project.samples }
    var walls: [SurveyWall] { project.walls }
    var obstacles: [SurveyObstacle] { project.obstacles }
    var cutouts: [SurveyCutout] { project.cutouts }
    var accessPoints: [SurveyAccessPoint] { project.accessPoints }
    var gpsTrack: [GeoPoint] { project.gpsTrack ?? [] }

    var displayedSamples: [SurveySample] {
        guard let selectedNetwork else { return project.samples }
        return project.samples.filter(selectedNetwork.matches)
    }

    func importFloorPlan() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose a floor plan")
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let image = NSImage(contentsOf: url), let data = pngData(for: image) else {
            statusMessage = String(localized: "No floor plan loaded") + " · " + url.lastPathComponent
            return
        }

        if !project.samples.isEmpty || !project.walls.isEmpty || !project.obstacles.isEmpty
            || !project.accessPoints.isEmpty || project.planWidthMeters != nil
            || project.planHeightMeters != nil
        {
            let alert = NSAlert()
            alert.messageText = String(localized: "Replace floor plan?")
            alert.informativeText = String(
                localized:
                    "Points, walls, rooms and APs keep their normalized coordinates (0–1) and are not rescaled. The stored plan width stays unchanged and the survey offset is recalculated from the points and APs; re-calibrate the plan width if the new plan has a different scale."
            )
            alert.addButton(withTitle: String(localized: "Replace"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        let name = store.newImageFileName(for: project.id)
        project.imageFileName = name
        project.updatedAt = Date()
        floorPlanData = data
        imageChanged = true
        guard save() else { return }
        statusMessage = String(localized: "Floor plan loaded. Click on the plan to record signal.")
    }

    func addSample(
        x: Double, y: Double, network: NetworkModel, coordinate: GeoPoint? = nil,
        neighborCount: Int? = nil, secondarySignalDbm: Int? = nil,
        coChannelNeighbors: Int? = nil, channelUtilization: Int? = nil
    ) {
        let clampedX = min(max(x, 0), 1)
        let clampedY = min(max(y, 0), 1)
        let sample = SurveySample(
            id: UUID(),
            x: clampedX,
            y: clampedY,
            rssi: network.signal,
            ssid: network.displaySSID,
            bssid: network.bssid,
            recordedAt: Date(),
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude,
            band: network.band == .unknown ? nil : network.band,
            legacyOnly: LegacyWiFiDetector.flag(network),
            noiseDbm: network.noise,
            generation: network.generation == .unknown ? nil : network.generation,
            txRateMbps: Self.transmitRate(for: network),
            neighborCount: neighborCount,
            secondarySignalDbm: secondarySignalDbm,
            channel: network.channel > 0 ? network.channel : nil,
            coChannelNeighbors: coChannelNeighbors,
            channelUtilization: channelUtilization
        )
        project.samples.append(sample)
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(
            format: String(localized: "Recorded %lld dBm for %@."), network.signal, network.displaySSID)
    }

    /// The interface's current transmit rate, recorded only when the sample's
    /// network is the one the interface is connected to: another BSSID's rate
    /// is not this point's measurement.
    private static func transmitRate(for network: NetworkModel) -> Double? {
        guard let interface = CWWiFiClient.shared().interface(),
            let connected = interface.bssid()?.lowercased(),
            connected == network.bssid.lowercased()
        else { return nil }
        let rate = interface.transmitRate()
        return rate > 0 ? rate : nil
    }

    /// Runs networkQuality once and stores its result on the newest point, so a
    /// walk can pair RSSI with the throughput actually available there. The
    /// network, interface and gateway are checked before and after the run; a
    /// changed link leaves the point without metrics.
    func measureLastSample() {
        guard !isMeasuringPoint, let sample = project.samples.last else { return }
        isMeasuringPoint = true
        Task {
            defer { isMeasuringPoint = false }
            do {
                let before = await measurementContextProvider()
                let report = try await throughputRunner(10)
                let ping = await gatewayPingRunner()
                let after = await measurementContextProvider()
                guard let index = project.samples.firstIndex(where: { $0.id == sample.id }) else {
                    return
                }
                let networkStillMatches =
                    !before.hasNetworkIdentity
                    || (Self.sampleMatches(sample, before) && before.matchesNetwork(after))
                let gatewayStillMatches = before.matchesGateway(after)
                let pingMatchesGateway: Bool = {
                    guard let ping else { return true }
                    guard let gateway = before.gateway, !gateway.isEmpty else { return false }
                    return ping.host.caseInsensitiveCompare(gateway) == .orderedSame
                }()
                guard networkStillMatches, gatewayStillMatches, pingMatchesGateway else {
                    statusMessage = String(
                        localized: "Network changed during measurement — point not updated.")
                    return
                }
                project.samples[index].downloadMbps = report.downloadMbps
                project.samples[index].uploadMbps = report.uploadMbps
                project.samples[index].latencyMilliseconds = report.latencyMilliseconds
                project.samples[index].responsiveness = report.responsiveness
                project.samples[index].jitterMilliseconds = ping?.jitterMilliseconds
                project.samples[index].lossPercent = ping?.packetLossPercent
                project.samples[index].measuredAt = report.testedAt
                project.samples[index].measurementContext =
                    before.hasNetworkIdentity ? before : nil
                project.updatedAt = Date()
                guard save() else { return }
                statusMessage = String(
                    format: String(localized: "Point measured · %@ · %@"),
                    report.downloadMbps.map { String(format: "%.0f Mbps", $0) }
                        ?? String(localized: "down —"),
                    report.latencyMilliseconds.map { String(format: "%.0f ms", $0) }
                        ?? String(localized: "latency —"))
            } catch {
                statusMessage = String(
                    format: String(localized: "Point measurement failed: %@"),
                    error.localizedDescription)
            }
        }
    }

    private static func sampleMatches(
        _ sample: SurveySample, _ context: SurveyMeasurementContext
    ) -> Bool {
        if let bssid = context.bssid, !bssid.isEmpty, !sample.bssid.isEmpty {
            return sample.bssid.caseInsensitiveCompare(bssid) == .orderedSame
        }
        if !context.ssid.isEmpty, !sample.ssid.isEmpty {
            return sample.ssid.caseInsensitiveCompare(context.ssid) == .orderedSame
        }
        return false
    }

    @MainActor
    private static func currentMeasurementContext() async -> SurveyMeasurementContext {
        let interface = CWWiFiClient.shared().interface()
        let channel = interface?.wlanChannel()
        let band: WiFiBand? =
            switch channel?.channelBand {
            case .band2GHz: .band24
            case .band5GHz: .band5
            case .band6GHz: .band6
            default: nil
            }
        let gateway = (try? await RouteTableReader().read())?
            .first(where: \.isDefault)?.gateway
        return SurveyMeasurementContext(
            interfaceName: interface?.interfaceName,
            ssid: interface?.ssid() ?? "",
            bssid: interface?.bssid()?.uppercased(),
            band: band,
            channel: channel?.channelNumber,
            gateway: gateway,
            capturedAt: Date())
    }

    /// Five pings to the default gateway: local jitter and loss, the parts of
    /// the path Wi-Fi owns. Nil when there is no gateway to ask.
    private static func gatewayPing() async -> PingStatistics? {
        guard
            let gateway = (try? await RouteTableReader().read())?
                .first(where: \.isDefault)?.gateway,
            !gateway.isEmpty
        else { return nil }
        return await PingService(probe: ICMPPingProbe()).run(
            host: gateway, count: 5, interval: 0.2, timeout: 1)
    }

    func removeSample(id: UUID) {
        let before = project.samples.count
        project.samples.removeAll { $0.id == id }
        guard project.samples.count != before else { return }
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(format: String(localized: "Point removed · %lld left."), project.samples.count)
    }

    func removeLastSample() {
        guard let sample = project.samples.last else { return }
        removeSample(id: sample.id)
    }

    func renameProject(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        project.name = trimmed
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(format: String(localized: "Renamed to %@."), trimmed)
    }

    func addWall(
        x1: Double, y1: Double, x2: Double, y2: Double,
        material: SurveyWallMaterial? = nil
    ) {
        project.walls.append(
            .new(
                x1: min(max(x1, 0), 1), y1: min(max(y1, 0), 1),
                x2: min(max(x2, 0), 1), y2: min(max(y2, 0), 1),
                material: material
            )
        )
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(
            format: String(localized: "Wall added · %lld dB attenuation."),
            Int(project.walls.last?.attenuationDb ?? 8))
    }

    func addObstacle(points: [SurveyPoint]) {
        guard points.count >= 3 else { return }
        let clamped = points.map {
            SurveyPoint(x: min(max($0.x, 0), 1), y: min(max($0.y, 0), 1))
        }
        project.obstacles.append(.new(points: clamped))
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(format: String(localized: "Room added · %lld rooms."), project.obstacles.count)
    }

    func addCutout(points: [SurveyPoint]) {
        guard points.count >= 3 else { return }
        let clamped = points.map {
            SurveyPoint(x: min(max($0.x, 0), 1), y: min(max($0.y, 0), 1))
        }
        project.cutouts.append(.new(points: clamped))
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(
            format: String(localized: "Cutout added · %lld areas."), project.cutouts.count)
    }

    /// Adds a named area. An empty name falls back to a numbered one, so the
    /// list in the report never shows a blank row.
    func addZone(points: [SurveyPoint], name: String) {
        guard points.count >= 3 else { return }
        let clamped = points.map {
            SurveyPoint(x: min(max($0.x, 0), 1), y: min(max($0.y, 0), 1))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved =
            trimmed.isEmpty
            ? String(format: String(localized: "Zone %lld"), project.zones.count + 1)
            : trimmed
        project.zones.append(.new(name: resolved, points: clamped))
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(
            format: String(localized: "Zone added · %lld zones."), project.zones.count)
    }

    func clearZones() {
        guard !project.zones.isEmpty else { return }
        project.zones.removeAll()
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(localized: "Zones cleared.")
    }

    func clearCutouts() {
        guard !project.cutouts.isEmpty else { return }
        project.cutouts.removeAll()
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(localized: "No-coverage areas cleared.")
    }

    func addAccessPoint(
        x: Double, y: Double, band: String, channel: Int,
        pattern: SurveyAntennaPattern = .omni, headingDegrees: Double = 0,
        name: String? = nil
    ) {
        project.accessPoints.append(
            .new(
                x: min(max(x, 0), 1), y: min(max(y, 0), 1), band: band, channel: channel,
                pattern: pattern, headingDegrees: headingDegrees, name: name)
        )
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(format: String(localized: "Predictive AP added · %lld APs."), project.accessPoints.count)
    }

    func setAntennaForAllAccessPoints(
        pattern: SurveyAntennaPattern, headingDegrees: Double
    ) {
        guard !project.accessPoints.isEmpty else { return }
        for index in project.accessPoints.indices {
            project.accessPoints[index].pattern = pattern
            project.accessPoints[index].headingDegrees = headingDegrees
        }
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(
            format: String(localized: "Antenna applied to %lld APs."),
            project.accessPoints.count)
    }

    /// Survey Planning 2.0 writes the suggested layout into the project.
    func applyPlannedAccessPoints(_ points: [SurveyPoint], band: String, channel: Int) {
        applyPlacedAccessPoints(
            points.map {
                .new(
                    x: min(max($0.x, 0), 1), y: min(max($0.y, 0), 1), band: band,
                    channel: channel)
            })
    }

    /// The G13 optimiser already knows every AP's band, channel and pattern, so
    /// its layout is applied as-is instead of being rebuilt from bare points.
    func applyPlacedAccessPoints(_ accessPoints: [SurveyAccessPoint]) {
        project.accessPoints = accessPoints
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(
            format: String(localized: "Planned %lld access points."), project.accessPoints.count)
    }

    /// Imports a GPX walk; the map view draws it and can tag samples.
    func setGPSTrack(_ points: [GeoPoint]) {
        project.gpsTrack = points.isEmpty ? nil : points
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(
            format: String(localized: "GPS track · %lld points · %.0f m."), points.count,
            GeoMath.spanMeters(points))
    }

    /// Attaches a current position to the newest sample, which is how a
    /// walk-through gets map coordinates without re-recording.
    func tagLastSample(latitude: Double, longitude: Double) {
        guard var sample = project.samples.last else { return }
        sample.latitude = latitude
        sample.longitude = longitude
        project.samples[project.samples.count - 1] = sample
        if project.gpsTrack?.isEmpty ?? true {
            project.gpsTrack = [GeoPoint(latitude: latitude, longitude: longitude)]
        } else {
            project.gpsTrack?.append(GeoPoint(latitude: latitude, longitude: longitude))
        }
        project.updatedAt = Date()
        scheduleSave()
        statusMessage = String(localized: "Last sample tagged with the current location.")
    }

    func clearAccessPoints() {
        project.accessPoints.removeAll()
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(localized: "Predictive APs cleared.")
    }

    func clearObstacles() {
        project.obstacles.removeAll()
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(localized: "Rooms cleared.")
    }

    func calibrateScale(realMeters: Double, normalizedDistance: Double) {
        guard realMeters > 0, normalizedDistance > 0 else { return }
        project.planWidthMeters = realMeters / normalizedDistance
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(
            format: String(localized: "Calibrated: plan width %.1f m."), project.planWidthMeters ?? 0)
    }

    /// G9: the pass/fail profile lives in the project, so it travels with the
    /// floor and is saved with the survey.
    var requirement: SurveyRequirement { project.requirement }

    func updateRequirement(_ requirement: SurveyRequirement) {
        project.requirement = requirement
        project.updatedAt = Date()
        scheduleSave()
    }

    /// Per-floor slab loss for the multi-floor predictor. Nil clears the
    /// override so the view's own default applies again.
    func setSlabAttenuation(_ value: Double?, for projectID: UUID) {
        guard flushPendingSave(), var target = projects.first(where: { $0.id == projectID }) else { return }
        guard target.slabAttenuationDb != value else { return }
        target.slabAttenuationDb = value
        // A hand-typed number is not a preset, so the name goes away with it.
        target.slabMaterial = SurveySlabMaterial.matching(value)
        target.updatedAt = Date()
        guard persist(target) else { return }
        if project.id == projectID { project = target }
    }

    /// Picks a named material and stores both the name and its loss, so the
    /// predictor and the label can never disagree.
    func setSlabMaterial(_ material: SurveySlabMaterial?, for projectID: UUID) {
        guard flushPendingSave(), var target = projects.first(where: { $0.id == projectID }) else { return }
        let value = material?.attenuationDb
        guard target.slabMaterial != material || target.slabAttenuationDb != value else { return }
        target.slabMaterial = material
        target.slabAttenuationDb = value
        target.updatedAt = Date()
        guard persist(target) else { return }
        if project.id == projectID { project = target }
    }

    func updateReportMetadata(title: String, client: String, planWidth: String, notes: String) {
        project.reportTitle = title.isEmpty ? nil : title
        project.clientName = client.isEmpty ? nil : client
        project.planWidthMeters = Double(planWidth.replacingOccurrences(of: ",", with: "."))
        project.reportNotes = notes.isEmpty ? nil : notes
        project.updatedAt = Date()
        save()
    }

    func floorImage(for project: SurveyProject) -> NSImage? {
        store.imageData(for: project).flatMap(NSImage.init(data:))
    }

    func writeExport(_ data: Data, to url: URL, success: String) {
        do {
            try data.write(to: url, options: .atomic)
            statusMessage = String(format: success, url.lastPathComponent)
        } catch {
            statusMessage = String(format: String(localized: "Export failed: %@"), error.localizedDescription)
        }
    }

    func exportAllFloorsPDF(networkName: String) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export all floors")
        panel.nameFieldStringValue = "LanFi-Survey-All-Floors.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard flushPendingSave() else { return }
        let all = projects.isEmpty ? [project] : projects
        let images = Dictionary(
            uniqueKeysWithValues: all.map { ($0.id, store.imageData(for: $0).flatMap(NSImage.init(data:))) })
        let data = SurveyReportExporter.makePortfolioPDF(
            projects: all, images: images, networkName: networkName
        )
        writeExport(data, to: url, success: String(localized: "Saved report: %@"))
    }

    func clearWalls() {
        project.walls.removeAll()
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(localized: "Walls cleared.")
    }

    func selectProject(id: UUID) {
        guard id != project.id else { return }
        // Preserve the current floor before switching away from it.
        guard save() else { return }
        guard let selected = projects.first(where: { $0.id == id }) else { return }
        project = selected
        floorPlanData = store.imageData(for: selected)
        statusMessage = String(
            format: String(localized: "Loaded %@ · %lld points"), selected.name, selected.samples.count)
    }

    /// Creates an image-less plan: a metre grid the user can draw walls, rooms
    /// and sample points on without importing anything.
    func createBlankPlan(name: String, widthMeters: Double, heightMeters: Double) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { project.name = trimmed }
        project.planWidthMeters = min(max(widthMeters, 3), 200)
        project.planHeightMeters = min(max(heightMeters, 3), 200)
        project.imageFileName = nil
        project.updatedAt = Date()
        floorPlanData = nil
        guard save() else { return }
        statusMessage = String(
            format: String(localized: "Blank plan created · %.0f × %.0f m. Draw walls and click to sample."),
            project.planWidthMeters ?? 0, project.planHeightMeters ?? 0)
    }

    func newFloor() {
        let alert = NSAlert()
        alert.messageText = String(localized: "New floor")
        alert.informativeText = String(localized: "Create a separate floor plan and survey.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 22))
        field.placeholderString = String(localized: "Floor name")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Create"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var newProject = SurveyProject.new(
            name: name.isEmpty ? String(localized: "New floor") : name)
        newProject.floorLevel = (projects.map(\.floorLevel).max() ?? -1) + 1
        guard flushPendingSave(), persist(newProject) else { return }
        project = newProject
        floorPlanData = nil
        statusMessage = String(
            format: String(localized: "Created %@. Import a floor plan to begin."), newProject.name)
    }

    func exportPDF(
        networkName: String, samples: [SurveySample]? = nil,
        layer: SurveyHeatLayer = .signal, predictive: Bool = false,
        radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        selectedAccessPointID: UUID? = nil, scaleOverride: HeatPalette.Scale? = nil
    ) {
        let panel = NSSavePanel()
        #if DEBUG
            if DemoData.isEnabled { panel.directoryURL = FileManager.default.temporaryDirectory }
        #endif
        panel.title = String(localized: "Export survey report")
        panel.nameFieldStringValue = "LanFi-Survey-\(project.name).pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = SurveyReportExporter.makePDF(
            project: project, image: floorPlanImage, networkName: networkName,
            samples: samples, layer: layer, predictive: predictive,
            radiusMeters: radiusMeters, selectedAccessPointID: selectedAccessPointID,
            scaleOverride: scaleOverride
        )
        writeExport(data, to: url, success: String(localized: "Saved report: %@"))
    }

    /// The plan plus the AP-by-AP appendix: one row per placed radio.
    func exportAccessPointReportPDF(networkName: String) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export survey report")
        panel.nameFieldStringValue = "LanFi-Survey-\(project.name)-APs.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = SurveyReportExporter.makeAPReportPDF(
            project: project, image: floorPlanImage, networkName: networkName)
        writeExport(data, to: url, success: String(localized: "Saved report: %@"))
    }

    /// The plan plus the per-channel appendix: one row per channel the walk
    /// used.
    func exportChannelReportPDF(networkName: String) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export survey report")
        panel.nameFieldStringValue = "LanFi-Survey-\(project.name)-Channels.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = SurveyReportExporter.makeChannelReportPDF(
            project: project, image: floorPlanImage, networkName: networkName)
        writeExport(data, to: url, success: String(localized: "Saved report: %@"))
    }

    /// report.
    @MainActor
    func exportBandReportPDF(
        networkName: String, layer: SurveyHeatLayer = .signal, predictive: Bool = false,
        radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        scaleOverride: HeatPalette.Scale? = nil
    ) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export band report")
        panel.nameFieldStringValue = "LanFi-Survey-\(project.name)-bands.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data = SurveyReportExporter.makeBandReportPDF(
            project: project, image: floorPlanImage, networkName: networkName,
            layer: layer, predictive: predictive, radiusMeters: radiusMeters,
            scaleOverride: scaleOverride)
        writeExport(data, to: url, success: String(localized: "Saved report: %@"))
    }

    /// Every measured point as CSV, for a spreadsheet or an outside tool.
    @MainActor
    func exportCSV(samples: [SurveySample]) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export points CSV")
        panel.nameFieldStringValue = "LanFi-Points-\(project.name).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let csv = SurveyCSVExport.csv(samples: samples, requirement: project.requirement)
        writeExport(Data(csv.utf8), to: url, success: String(localized: "Saved points: %@"))
    }

    /// Merges points from a CSV (ours, or a hand-edited one) into this floor.
    @MainActor
    func importCSV() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import points CSV")
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let imported = try SurveyCSVImport.parse(text)
            guard !imported.isEmpty else {
                statusMessage = String(localized: "No points found in the CSV")
                return
            }
            project.samples.append(contentsOf: imported)
            project.updatedAt = Date()
            guard save() else { return }
            statusMessage = String(
                format: String(localized: "Imported %lld points"), imported.count)
        } catch {
            statusMessage = String(format: String(localized: "Import failed: %@"), error.localizedDescription)
        }
    }

    /// Vector export: the floor plan image stays an image, everything LanFi
    /// draws on top is SVG that another tool can process or scale.
    @MainActor
    func exportSVG(
        samples: [SurveySample], layer: SurveyHeatLayer, predictive: Bool,
        opacity: Double, radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        selectedAccessPointID: UUID? = nil, scaleOverride: HeatPalette.Scale? = nil
    ) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export plan SVG")
        panel.nameFieldStringValue = "LanFi-Plan-\(project.name)-\(layer.rawValue).svg"
        panel.allowedContentTypes = [UTType(filenameExtension: "svg") ?? .xml]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let size = exportSize()
        let layers = heatmapLayers(
            samples: samples, layer: layer, predictive: predictive, size: size,
            selectedAccessPointID: selectedAccessPointID)
        let svg = SurveySVGExporter.svg(
            project: project,
            samples: samples,
            floorPlanPNG: floorPlanPNGData,
            grid: layers.grid,
            scale: scaleOverride ?? layers.scale,
            options: SurveySVGOptions(
                size: size, layer: layer, predictive: predictive,
                requirement: project.requirement, heatOpacity: opacity,
                radiusMeters: radiusMeters,
                selectedAccessPointID: selectedAccessPointID,
                imageAspectRatio: floorPlanImage.flatMap {
                    $0.size.width > 0 ? Double($0.size.height / $0.size.width) : nil
                }))
        writeExport(Data(svg.utf8), to: url, success: String(localized: "Saved plan: %@"))
    }

    /// The export canvas keeps the floor plan's aspect ratio, or the plan's
    /// metre ratio when there is no image.
    var exportPlanMeters: (width: Double, height: Double) {
        project.planMeters(
            imageAspectRatio: floorPlanImage.flatMap {
                $0.size.width > 0 ? Double($0.size.height / $0.size.width) : nil
            })
    }

    func exportSize() -> CGSize {
        if let size = floorPlanImage?.size, size.width > 0, size.height > 0 {
            return SurveyHeatGeometry.exportSize(aspect: size.height / size.width)
        }
        let meters = exportPlanMeters
        return SurveyHeatGeometry.exportSize(aspect: meters.height / meters.width)
    }

    /// One request for both exports, so PNG and SVG cannot disagree about the
    /// grid or the scale.
    func heatmapLayers(
        samples: [SurveySample], layer: SurveyHeatLayer, predictive: Bool, size: CGSize,
        selectedAccessPointID: UUID?
    ) -> (
        grid: SurveyHeatGrid, scale: HeatPalette.Scale, planWidth: Double, planHeight: Double
    ) {
        let cell = 6.0
        let meters = exportPlanMeters
        let planWidth = meters.width
        let planHeight = meters.height
        let request = SurveyHeatmapRequest(
            columns: max(1, Int(size.width / cell)),
            rows: max(1, Int(size.height / cell)),
            cellSize: cell,
            pixelWidth: Double(size.width),
            pixelHeight: Double(size.height),
            samples: samples,
            walls: walls,
            obstacles: obstacles,
            accessPoints: accessPoints,
            predictiveMode: predictive,
            planWidthMeters: planWidth,
            planHeightMeters: planHeight,
            calibrationDb: SurveyCalibrationCalculator.compute(project: project)?.offsetDb ?? 0,
            cutouts: cutouts,
            layer: layer,
            throughputCurve: SurveyThroughputCurve.build(from: samples),
            requirement: project.requirement,
            selectedAccessPointID: selectedAccessPointID
        )
        let grid = request.build()
        let values =
            predictive
            ? grid.cells.compactMap { $0 }
            : samples.compactMap {
                SurveyHeatLayer.measuredValue(
                    $0, layer: layer, requirement: project.requirement)
            }
        return (grid, layer.scale(from: values), planWidth, planHeight)
    }

    private var floorPlanPNGData: Data? {
        guard let image = floorPlanImage, let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff)
        else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    #if DEBUG
        /// Snapshot harness only: an in-memory floor with samples, walls and
        /// predicted APs. Never saved, so the reviewer's survey files stay put.
        func loadDemoProject() {
            pendingSave?.cancel()
            pendingSave = nil
            saveFailed = false
            imageChanged = false
            var demo =
                CommandLine.arguments.contains("--demo-blank")
                ? SurveyProject.new(name: "Demo") : DemoData.surveyProject()
            if CommandLine.arguments.contains("--demo-missing-plan") {
                demo.imageFileName = "Demo.png"
            }
            project = demo
            projects = [demo]
            snapshots = []
            floorPlanData = nil
            selectedNetwork = nil
            statusMessage = String(
                format: String(localized: "Loaded %@ · %lld points"), demo.name,
                demo.samples.count)
        }
    #endif

    func clearSamples() {
        project.samples.removeAll()
        project.updatedAt = Date()
        guard save() else { return }
        statusMessage = String(localized: "Survey points cleared.")
    }

    private var protectedImageNames: Set<String> {
        Set(snapshots.compactMap { $0.project.imageFileName })
    }

    private func persist(_ floor: SurveyProject, imageData: Data? = nil) -> Bool {
        #if DEBUG
            if DemoData.isEnabled {
                var catalog = SurveyCatalog(projects: projects)
                catalog.upsert(floor)
                projects = catalog.projects
                return true
            }
        #endif
        do {
            let saved = try store.save(
                floor, imageData: imageData, preservingImageNames: protectedImageNames)
            var catalog = SurveyCatalog(projects: projects)
            catalog.upsert(saved)
            projects = catalog.projects
            return true
        } catch {
            statusMessage = String(
                format: String(localized: "Could not save the survey: %@"), error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func save() -> Bool {
        guard persist(project, imageData: imageChanged ? floorPlanData : nil) else {
            saveFailed = true
            return false
        }
        imageChanged = false
        saveFailed = false
        pendingSave?.cancel()
        pendingSave = nil
        statusMessage = String(localized: "Survey saved locally.")
        return true
    }

    /// A delayed save reads the active floor. Finish it before replacing that floor.
    @discardableResult
    func flushPendingSave() -> Bool {
        (pendingSave == nil && !saveFailed) || save()
    }

    func selectLatest() {
        guard flushPendingSave() else { return }
        let loaded = store.projects()
        guard let latest = loaded.first else { return }
        projects = loaded
        project = latest
        floorPlanData = store.imageData(for: latest)
        statusMessage = String(format: String(localized: "Loaded %@."), latest.name)
    }

    /// True while a debounced write is scheduled or the last write failed.
    var hasPendingWrite: Bool { pendingSave != nil || saveFailed }

    /// Real exit gate for window close and app quit. A failed pending write
    /// shows Retry/Cancel; Cancel stops the close or quit. Retry can fail
    /// again and ask again, so a single failed retry cannot lose the edit.
    func prepareForExit() -> Bool {
        while !flushPendingSave() {
            let message = statusMessage
            let shouldRetry = retryPrompt?(message) ?? Self.showExitPrompt(message: message)
            if !shouldRetry { return false }
        }
        return true
    }

    private static func showExitPrompt(message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Survey save failed")
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: "Retry"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in _ = self?.save() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func pngData(for image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
            let rep = NSBitmapImageRep(data: tiff)
        else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
