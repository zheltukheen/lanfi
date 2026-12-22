import LanFiCore
import SwiftUI
import AppKit
import Accessibility
import Charts

struct SurveyView: View {
    @ObservedObject var analyzer: AnalyzerViewModel
    @ObservedObject var survey: SurveyViewModel
    @State private var mode: SurveyToolMode = .sample
    @State private var pendingWallStart: CGPoint?
    @State private var wallMaterial: SurveyWallMaterial = .drywall
    @State private var antennaPattern: SurveyAntennaPattern = .omni
    @State private var antennaHeading = 0.0
    @State private var useCalibration = true
    @State private var roomPoints: [SurveyPoint] = []
    @State private var cutoutPoints: [SurveyPoint] = []
    @State private var zonePoints: [SurveyPoint] = []
    @State private var lastWalkSample = Date.distantPast
    @State private var showReportSettings = false
    @AppStorage(AppSettingsKey.surveyHeatmapDetail.rawValue) private var heatmapDetail = "balanced"
    @AppStorage(AppSettingsKey.surveyHeatmapOpacity.rawValue) private var heatOpacity = 0.5
    @AppStorage(AppSettingsKey.surveyShowHeatmap.rawValue) private var showsHeatmap = true
    @AppStorage(AppSettingsKey.surveyHeatmapRadius.rawValue) private var heatRadius = 5.0
    @AppStorage(AppSettingsKey.surveyHeatmapRanges.rawValue) private var heatRangesJSON = ""
    @AppStorage(AppSettingsKey.surveyHeatmapBandScope.rawValue) private var heatmapBandScopeRaw = "all"
    @State private var show3DFloors = false
    @State private var calibrationPoints: [SurveyPoint] = []
    @State private var showingClearConfirm = false
    @State private var pendingClear: PendingSurveyClear?

    private struct PendingSurveyClear: Identifiable {
        let id = UUID()
        let title: String
        let action: () -> Void
    }
    @State private var showingBlankPlan = false
    @State private var showingPlanning = false
    @State private var showingMap = false
    @State private var showingBandComparison = false
    @State private var showingSnapshots = false
    @State private var heatGrid: SurveyHeatGrid?
    @State private var hoveredCell: HoveredHeatCell?
    @State private var heatBuildTask: Task<SurveyHeatGrid, Never>?
    @State private var heatScale = HeatPalette.Scale.standard
    @State private var heatLayer: SurveyHeatLayer = .signal
    @State private var heatAccessPointID: UUID?
    /// Pan and zoom of the plan view. The heat grid is still built for the
    /// fitted sheet; these only transform what is drawn, so sampling and the
    /// overlay geometry keep working in plan coordinates.
    @State private var planZoom: CGFloat = 1
    @State private var planPan: CGSize = .zero
    @State private var panStart: CGSize?
    @State private var zoomStart: CGFloat?

    private var selectedNetwork: NetworkModel? {
        guard let id = survey.selectedNetworkId else { return nil }
        return analyzer.networks.first { $0.id == id }
    }

    private var captureNetwork: NetworkModel? {
        selectedNetwork ?? analyzer.networks.max { $0.signal < $1.signal }
    }

    private var displayedSamples: [SurveySample] {
        survey.samples(for: selectedNetwork)
    }

    /// What the heatmap draws: the walk, narrowed to one band when the user
    /// asks for it. Lists and the pass/fail card still see the whole walk.
    private var heatSamples: [SurveySample] {
        bandScope.filter(displayedSamples)
    }

    private var bandScope: SurveyBandScope {
        SurveyBandScope(rawValue: heatmapBandScopeRaw) ?? .all
    }

    /// What each layer can actually draw here, so the legend explains an empty
    /// plan instead of leaving it blank.
    private var heatContext: SurveyHeatContext {
        SurveyHeatContext(
            isPredictive: mode == .predictive,
            samples: heatSamples,
            accessPointCount: survey.accessPoints.count,
            requirement: survey.requirement,
            // A cheap presence test: building the curve here would repeat on
            // every pan/zoom frame, and the Throughput card already explains a
            // refused curve in detail.
            hasThroughputCurve: heatSamples.contains { $0.downloadMbps != nil })
    }

    private var heatAvailability: SurveyHeatAvailability {
        heatLayer.availability(in: heatContext)
    }

    private var heatRanges: [String: SurveyHeatRange] {
        guard let data = heatRangesJSON.data(using: .utf8),
            let ranges = try? JSONDecoder().decode(
                [String: SurveyHeatRange].self, from: data)
        else { return [:] }
        return ranges
    }

    private var manualHeatRange: SurveyHeatRange? {
        heatRanges[heatLayer.rawValue]
    }

    private var manualHeatScale: HeatPalette.Scale? {
        manualHeatRange.map { HeatPalette.Scale(lower: $0.lower, upper: $0.upper) }
    }

    /// The window every surface paints with: the user's manual one for this
    /// layer, or the automatic one.
    private var effectiveHeatScale: HeatPalette.Scale {
        manualHeatScale ?? heatScale
    }

    private var manualHeatRangeBinding: Binding<SurveyHeatRange?> {
        Binding(
            get: { manualHeatRange },
            set: { value in
                var ranges = heatRanges
                if let value, value.isValid {
                    ranges[heatLayer.rawValue] = value
                } else {
                    ranges.removeValue(forKey: heatLayer.rawValue)
                }
                if let data = try? JSONEncoder().encode(ranges) {
                    heatRangesJSON = String(decoding: data, as: UTF8.self)
                }
            })
    }

    /// Only the generations present in the walk get a legend swatch.
    private var presentPhyStandards: [WiFiStandard] {
        let recorded = Set(heatSamples.compactMap(\.generation))
        return WiFiStandard.allCases.filter { recorded.contains($0) }
    }

    private var calibration: SurveyCalibration? {
        SurveyCalibrationCalculator.compute(project: survey.project)
    }

    private var calibrationOffset: Double {
        useCalibration ? (calibration?.offsetDb ?? 0) : 0
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 0) {
                surveyInspector
                    .frame(width: DesignToken.Layout.inspectorWidth)
                Divider()
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
            }
        }
        .frame(minWidth: 980, minHeight: 620)
        .background(Theme.Surface.window)
        .onChange(of: heatLayer) { layer in
            // Until the new grid arrives the legend must not show the previous
            // layer's window with the new unit.
            heatScale = layer.fixedScale ?? layer.fallbackScale
        }
        .sheet(isPresented: $showReportSettings) {
            SurveyReportSettingsView(survey: survey)
        }
        .sheet(isPresented: $show3DFloors) {
            MultiFloorSurveyView(survey: survey)
        }
        .sheet(isPresented: $showingBlankPlan) {
            BlankPlanSheet(survey: survey)
        }
        .sheet(isPresented: $showingPlanning) {
            SurveyPlanningView(survey: survey)
        }
        .sheet(isPresented: $showingMap) {
            SurveyMapSheet(survey: survey)
        }
        .sheet(isPresented: $showingBandComparison) {
            SurveyBandComparisonView(
                project: survey.project, samples: displayedSamples,
                floorPlan: survey.floorPlanImage, layer: heatLayer,
                requirement: survey.requirement, radiusMeters: heatRadius)
        }
        .sheet(isPresented: $showingSnapshots) {
            SurveySnapshotsView(survey: survey)
        }
        .onDisappear {
            heatBuildTask?.cancel()
            survey.flushPendingSave()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            survey.flushPendingSave()
        }
        .alert("Clear all survey points?", isPresented: $showingClearConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Points", role: .destructive) { survey.clearSamples() }
        } message: {
            Text("Walls, rooms and predictive access points stay in place.")
        }
        .confirmationDialog(
            pendingClear?.title ?? "",
            isPresented: Binding(
                get: { pendingClear != nil },
                set: { if !$0 { pendingClear = nil } }),
            titleVisibility: .visible,
            presenting: pendingClear
        ) { item in
            Button(String(localized: "Clear"), role: .destructive) {
                item.action()
                pendingClear = nil
            }
            Button("Cancel", role: .cancel) { pendingClear = nil }
        } message: { _ in
            Text("Removed drawing elements cannot be restored.")
        }
    }

    /// One compact strip. The screen used to stack two rows of toolbars under
    /// the tool header, which cost a third of the window before the plan even
    /// started; the actions that do not belong in a header live in two menus.
    private var header: some View {
        ToolkitHeaderBar {
            HStack(spacing: DesignToken.Spacing.small) {
                Picker(
                    String(localized: "Floor"),
                    selection: Binding(
                        get: { survey.project.id },
                        set: { survey.selectProject(id: $0) }
                    )
                ) {
                    ForEach(survey.projects) { project in
                        Text(project.name).tag(project.id)
                    }
                }
                .frame(width: DesignToken.Layout.controlWidthComfortable)
                .controlSize(.small)

                ToolbarIconButton(
                    systemImage: "plus.rectangle.on.rectangle", label: "New floor",
                    help: "New floor"
                ) { survey.newFloor() }

                ToolbarIconButton(
                    systemImage: "square.3.layers.3d", label: "Multi-floor 3D view",
                    help: "Multi-floor 3D view"
                ) { show3DFloors = true }

                Divider().frame(height: 18)

                ToolbarIconButton(
                    systemImage: "square.grid.3x3.topleft.filled", label: "Plan",
                    help: "Plan AP placement and track the active survey"
                ) { showingPlanning = true }

                ToolbarIconButton(
                    systemImage: "map", label: "Map",
                    help: "GPS-tagged samples and GPX tracks"
                ) { showingMap = true }

                Divider().frame(height: 18)

                networkMenu

                if let selectedNetwork {
                    Text(
                        "\(selectedNetwork.signal) dBm · \(selectedNetwork.bandLabel) · ch \(selectedNetwork.channel)"
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                }
            }
        } trailing: {
            HStack(spacing: DesignToken.Spacing.small) {
                fileMenu
                overflowMenu
            }
        }
    }

    private var networkMenu: some View {
        Menu {
            Button(String(localized: "All networks")) { survey.selectedNetworkId = nil }
            ForEach(analyzer.networks.sorted { $0.signal > $1.signal }) { network in
                Button("\(network.displaySSID) · \(network.bssid)") {
                    survey.selectedNetworkId = network.id
                }
            }
        } label: {
            AppMenuLabel(
                title: selectedNetwork?.displaySSID ?? String(localized: "All networks"),
                systemImage: "wifi",
                isActive: selectedNetwork != nil)
        }
        .appMenuStyle()
        .help("Network")
        .accessibilityLabel("Network")
    }

    private var fileMenu: some View {
        Menu {
            Button(String(localized: "Import Floor Plan"), systemImage: "photo") {
                survey.importFloorPlan()
            }
            Button(String(localized: "New Plan"), systemImage: "square.dashed") {
                showingBlankPlan = true
            }
            Button(String(localized: "Save"), systemImage: "square.and.arrow.down") {
                survey.save()
            }
            Divider()
            Menu(String(localized: "PDF")) {
                Button(String(localized: "This floor")) {
                    survey.exportPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks",
                        samples: heatSamples, layer: heatLayer,
                        predictive: mode == .predictive, radiusMeters: heatRadius,
                        selectedAccessPointID: heatAccessPointID,
                        scaleOverride: manualHeatScale)
                }
                Button(String(localized: "All floors")) {
                    survey.exportAllFloorsPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks")
                }
                Button(String(localized: "Bands")) {
                    survey.exportBandReportPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks",
                        layer: heatLayer, predictive: mode == .predictive,
                        radiusMeters: heatRadius, scaleOverride: manualHeatScale)
                }
                Button(String(localized: "AP by AP")) {
                    survey.exportAccessPointReportPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks")
                }
                Button(String(localized: "Channels")) {
                    survey.exportChannelReportPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks")
                }
            }
            Button(String(localized: "Report"), systemImage: "doc.badge.gearshape") {
                showReportSettings = true
            }
            Button(String(localized: "Export Heatmap PNG…"), systemImage: "photo") {
                survey.exportHeatmapPNG(
                    samples: heatSamples, layer: heatLayer,
                    predictive: mode == .predictive, opacity: heatOpacity,
                    radiusMeters: heatRadius, selectedAccessPointID: heatAccessPointID,
                    scaleOverride: manualHeatScale)
            }
            Button(String(localized: "Export Points CSV…"), systemImage: "tablecells") {
                survey.exportCSV(samples: displayedSamples)
            }
            .disabled(displayedSamples.isEmpty)
            Button(String(localized: "Import Points CSV…"), systemImage: "square.and.arrow.down") {
                survey.importCSV()
            }
            Button(String(localized: "Export Plan SVG…"), systemImage: "square.on.circle") {
                survey.exportSVG(
                    samples: heatSamples, layer: heatLayer,
                    predictive: mode == .predictive, opacity: heatOpacity,
                    radiusMeters: heatRadius, selectedAccessPointID: heatAccessPointID,
                    scaleOverride: manualHeatScale)
            }
            Divider()
            Button(String(localized: "Clear Points"), role: .destructive) {
                showingClearConfirm = true
            }
            .disabled(survey.samples.isEmpty)
        } label: {
            AppIconMenuLabel(systemImage: "folder")
        }
        .appMenuStyle()
        .help("Plan file")
        .accessibilityLabel("Plan file")
    }

    private var overflowMenu: some View {
        Menu {
            Picker(String(localized: "Heatmap detail"), selection: $heatmapDetail) {
                Text("Fast").tag("fast")
                Text("Balanced").tag("balanced")
                Text("High").tag("high")
            }
            if mode == .predictive, survey.accessPoints.count > 1 {
                Picker(String(localized: "Heatmap AP"), selection: $heatAccessPointID) {
                    Text(String(localized: "All access points")).tag(Optional<UUID>.none)
                    ForEach(Array(survey.accessPoints.enumerated()), id: \.element.id) {
                        index, ap in
                        Text(ap.displayName(index: index)).tag(Optional(ap.id))
                    }
                }
            }
            Button(String(localized: "Compare bands…"), systemImage: "rectangle.split.3x1") {
                showingBandComparison = true
            }
            .disabled(displayedSamples.isEmpty)
            Button(String(localized: "Zone variations…"), systemImage: "clock.arrow.circlepath") {
                showingSnapshots = true
            }
            Picker(String(localized: "Heatmap bands"), selection: $heatmapBandScopeRaw) {
                ForEach(SurveyBandScope.allCases) { scope in
                    Text(scope.title).tag(scope.rawValue)
                }
            }
            Picker(String(localized: "Detection radius"), selection: $heatRadius) {
                Text("2 m").tag(2.0)
                Text("5 m").tag(5.0)
                Text("8 m").tag(8.0)
                Text("12 m").tag(12.0)
            }
            Divider()
            Button(String(localized: "Draw Room"), systemImage: "rectangle.dashed") {
                select(.room)
            }
            .disabled(mode == .room)
            Button(String(localized: "Finish Room")) { finishRoom() }
                .disabled(roomPoints.count < 3)
            Button(String(localized: "Clear Rooms"), role: .destructive) {
                pendingClear = PendingSurveyClear(title: String(localized: "Clear Rooms")) {
                    survey.clearObstacles()
                    roomPoints = []
                }
            }
            .disabled(survey.obstacles.isEmpty)
            Button(String(localized: "Draw zone"), systemImage: "square.dashed") {
                select(.zone)
            }
            .disabled(mode == .zone)
            Button(String(localized: "Finish Zone")) { finishZone() }
                .disabled(zonePoints.count < 3)
            Button(String(localized: "Clear Zones"), role: .destructive) {
                pendingClear = PendingSurveyClear(title: String(localized: "Clear Zones")) {
                    survey.clearZones()
                    zonePoints = []
                }
            }
            .disabled(survey.project.zones.isEmpty)
            Button(String(localized: "Finish Cutout")) { finishCutout() }
                .disabled(cutoutPoints.count < 3)
            Button(String(localized: "Clear Cutouts"), role: .destructive) {
                pendingClear = PendingSurveyClear(title: String(localized: "Clear Cutouts")) {
                    survey.clearCutouts()
                    cutoutPoints = []
                }
            }
            .disabled(survey.cutouts.isEmpty)
            Button(String(localized: "Clear Predictive APs"), role: .destructive) {
                pendingClear = PendingSurveyClear(
                    title: String(localized: "Clear Predictive APs")
                ) {
                    survey.clearAccessPoints()
                }
            }
            .disabled(survey.accessPoints.isEmpty)
            Divider()
            Button(
                mode == .calibrate
                    ? String(localized: "Cancel Calibration")
                    : String(localized: "Calibrate Scale")
            ) {
                if mode == .calibrate {
                    select(.sample)
                } else {
                    select(.calibrate)
                }
            }
            Picker(String(localized: "Wall material"), selection: $wallMaterial) {
                ForEach(SurveyWallMaterial.allCases) { material in
                    Text("\(material.title) · \(Int(material.attenuationDb)) dB").tag(material)
                }
            }
            Picker(String(localized: "Antenna"), selection: $antennaPattern) {
                ForEach(SurveyAntennaPattern.allCases) { pattern in
                    Text(pattern.title).tag(pattern)
                }
            }
            Picker(String(localized: "Heading"), selection: $antennaHeading) {
                ForEach(Array(stride(from: 0.0, to: 360.0, by: 45.0)), id: \.self) { heading in
                    Text(headingLabel(heading)).tag(heading)
                }
            }
            .disabled(antennaPattern == .omni)
            Button(String(localized: "Apply antenna to all APs")) {
                survey.setAntennaForAllAccessPoints(
                    pattern: antennaPattern, headingDegrees: antennaHeading)
            }
            .disabled(survey.accessPoints.isEmpty)
            Toggle(String(localized: "Calibrate from samples"), isOn: $useCalibration)
                .disabled(calibration == nil)
            Button(String(localized: "Clear Walls"), role: .destructive) {
                pendingClear = PendingSurveyClear(title: String(localized: "Clear Walls")) {
                    survey.clearWalls()
                    pendingWallStart = nil
                }
            }
            .disabled(survey.walls.isEmpty)
        } label: {
            AppIconMenuLabel(systemImage: "ellipsis.circle")
        }
        .appMenuStyle()
        .help("Structure")
        .accessibilityLabel("More tools")
    }

    // MARK: - Inspector

    private var surveyInspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                SurveyHeaderCard(
                    project: survey.project, statusMessage: survey.statusMessage)
                SurveyMetricsCard(
                    samples: displayedSamples, walls: survey.walls.count,
                    rooms: survey.obstacles.count,
                    accessPoints: survey.accessPoints.count,
                    calibrationText: useCalibration ? calibration?.summary : nil)
                SurveyValidationCard(survey: survey, samples: displayedSamples)
                SurveyThroughputCard(samples: displayedSamples, band: selectedNetwork?.band)
                SurveyToolCard(mode: mode, onSelect: select)
                networkCard
                if survey.hasPlan {
                    SurveyPointsCard(
                        samples: displayedSamples, heatLayer: heatLayer,
                        requirement: survey.requirement,
                        isMeasuring: survey.isMeasuringPoint,
                        onMeasure: { survey.measureLastSample() },
                        onUndo: { survey.removeLastSample() },
                        onRemove: { survey.removeSample(id: $0) },
                        onClear: { showingClearConfirm = true })
                }
                SurveyTipsCard()
            }
            .padding(DesignToken.Spacing.medium)
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.45))
    }

    private func drawFailureRing(
        context: GraphicsContext, rect: CGRect, failure: SurveyValidationReport.Failure
    ) {
        let point = CGPoint(
            x: rect.minX + failure.x * rect.width,
            y: rect.minY + failure.y * rect.height)
        context.stroke(
            Path(ellipseIn: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)),
            with: .color(AppPalette.danger), lineWidth: 2)
    }

    private var networkCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("Capture")
                if let network = captureNetwork {
                    Text(network.displaySSID)
                        .font(Theme.Typography.captionEmphasis)
                        .lineLimit(1)
                    Text("\(network.signal) dBm · \(network.bandLabel) · ch \(network.channel)")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                    Text(selectedNetwork == nil ? "Strongest visible network" : "Selected network")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    Text("No Wi-Fi networks visible. Start a scan in the Wi-Fi Analyzer.")
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                }
            }
        }
    }

    private func headingLabel(_ degrees: Double) -> String {
        let directions = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
        let index = Int((degrees / 45).rounded()) % directions.count
        return "\(Int(degrees))° \(directions[index])"
    }

    /// Switching tools clears the half-finished geometry of the previous one, so
    /// a half-drawn wall cannot surprise the next click in another mode.
    private func select(_ newMode: SurveyToolMode) {
        mode = newMode
        if newMode != .calibrate { calibrationPoints = [] }
        if newMode != .room { roomPoints = [] }
        if newMode != .cutout { cutoutPoints = [] }
        if newMode != .zone { zonePoints = [] }
        if newMode != .wall { pendingWallStart = nil }
        survey.statusMessage = newMode.activationMessage
    }

    @ViewBuilder
    private var content: some View {
        if !survey.hasPlan {
            ScrollView {
                VStack(spacing: DesignToken.Layout.contentPadding) {
                    Image(systemName: "map.fill")
                        .font(Theme.Typography.emptyStateIcon)
                        .foregroundColor(.accentColor.opacity(0.75))
                    Text("Start a site survey")
                        .font(Theme.Typography.pageTitle)
                    Text(
                        "Import a floor plan, record signal strength around the space, and see a continuous coverage heatmap."
                    )
                    .font(Theme.Typography.bodyText)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)

                    HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                        onboardingStep(
                            icon: "photo", title: "1 · Floor plan",
                            detail: "Import a PNG/JPEG, or create a blank metre grid and draw walls by hand.")
                        onboardingStep(
                            icon: "hand.tap", title: "2 · Record",
                            detail: "Click on the plan or use Walk mode to sample the selected network.")
                        onboardingStep(
                            icon: "square.3.layers.3d", title: "3 · Analyse",
                            detail: "Add walls and rooms, place predictive APs and export a PDF.")
                    }
                    .frame(maxWidth: 760)

                    HStack(spacing: DesignToken.Spacing.compact) {
                        Button {
                            survey.importFloorPlan()
                        } label: {
                            Label("Import Floor Plan", systemImage: "photo")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        Button {
                            showingBlankPlan = true
                        } label: {
                            Label("New Blank Plan", systemImage: "square.dashed")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        Button {
                            survey.newFloor()
                        } label: {
                            Label("New Floor", systemImage: "plus.rectangle.on.rectangle")
                        }
                        .controlSize(.large)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(DesignToken.Layout.emptyStatePadding)
            }
        } else {
            GeometryReader { geo in
                // The sheet is the drawable area. Everything below — grid,
                // heat, overlays, gesture — uses its own local frame, so a
                // click can never be off by the letterbox offset and the
                // overlays can never leave the plan.
                let rect = fittedRect(in: geo.size)
                let sheet = CGRect(origin: .zero, size: rect.size)
                // The drawn sheet after zoom and pan. Geometry lands here, but
                // strokes and glyphs keep their screen size.
                let viewport = SurveyPlanViewport(
                    sheet: sheet, zoom: planZoom, pan: planPan)
                let zoomedSheet = viewport.zoomedSheet
                let cell: CGFloat =
                    heatmapDetail == "fast" ? 8 : (heatmapDetail == "high" ? 4 : 6)
                // One grid cell per screen cell of the zoomed plan, so zooming
                // in adds detail instead of stretching the same blocks.
                let maximumCells = 2_000_000
                let wantedColumns = max(1, Int(zoomedSheet.width / cell))
                let wantedRows = max(1, Int(zoomedSheet.height / cell))
                let shrink = min(
                    1,
                    (Double(maximumCells) / Double(wantedColumns * wantedRows))
                        .squareRoot())
                let columns = max(1, Int(Double(wantedColumns) * shrink))
                let rows = max(1, Int(Double(wantedRows) * shrink))
                let planMeters = survey.project.planMeters(
                    imageAspectRatio: planImageAspect)
                let planWidthMeters = planMeters.width
                let planHeightMeters = planMeters.height
                let throughputCurve = SurveyThroughputCurve.build(
                    from: heatSamples, band: selectedNetwork?.band)
                let request = SurveyHeatmapRequest(
                    columns: columns, rows: rows, cellSize: Double(cell),
                    pixelWidth: Double(zoomedSheet.width),
                    pixelHeight: Double(zoomedSheet.height),
                    samples: heatSamples, walls: survey.walls,
                    obstacles: survey.obstacles, accessPoints: survey.accessPoints,
                    predictiveMode: mode == .predictive,
                    // Must match `fittedRect` and `drawPlanGrid`, or the
                    // predicted coverage is drawn at the wrong scale.
                    planWidthMeters: planWidthMeters,
                    planHeightMeters: planHeightMeters,
                    calibrationDb: calibrationOffset,
                    cutouts: survey.project.cutouts,
                    layer: heatLayer,
                    throughputCurve: throughputCurve,
                    requirement: survey.requirement,
                    selectedAccessPointID: heatAccessPointID
                )
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    ZStack(alignment: .topLeading) {
                        if let image = survey.floorPlanImage {
                            Image(nsImage: image)
                                .resizable()
                                .interpolation(.high)
                                .frame(
                                    width: zoomedSheet.width, height: zoomedSheet.height
                                )
                                .position(x: zoomedSheet.midX, y: zoomedSheet.midY)
                        }
                        Canvas { context, _ in
                            let renderer = SurveyPlanRenderer(
                                project: survey.project, samples: heatSamples,
                                planWidthMeters: planWidthMeters,
                                planHeightMeters: planHeightMeters,
                                calibrationDb: calibrationOffset,
                                isPredictive: mode == .predictive,
                                heatLayer: heatLayer, pendingWallStart: pendingWallStart,
                                roomPoints: roomPoints, cutoutPoints: cutoutPoints,
                                zonePoints: zonePoints, calibrationPoints: calibrationPoints)
                            if survey.floorPlanImage == nil {
                                renderer.drawPlanGrid(context: context, rect: zoomedSheet)
                            }
                            if let heatGrid {
                                if showsHeatmap {
                                    renderer.drawHeatGrid(
                                        context: context, rect: zoomedSheet, grid: heatGrid,
                                        scale: effectiveHeatScale, opacity: heatOpacity,
                                        confidenceRadiusMeters: heatRadius)
                                }
                            }
                            for sample in heatSamples {
                                let point = CGPoint(
                                    x: zoomedSheet.minX + sample.x * zoomedSheet.width,
                                    y: zoomedSheet.minY + sample.y * zoomedSheet.height
                                )
                                renderer.drawSample(
                                    context: context, at: point,
                                    rssi: SurveyHeatLayer.measuredValue(
                                        sample, layer: heatLayer,
                                        requirement: survey.requirement),
                                    scale: effectiveHeatScale)
                            }
                            if survey.requirement.isEnabled,
                                let validation = SurveyValidator.evaluate(
                                    samples: heatSamples,
                                    requirement: survey.requirement)
                            {
                                for failure in validation.failures {
                                    drawFailureRing(
                                        context: context, rect: zoomedSheet, failure: failure)
                                }
                            }
                            renderer.drawWalls(context: context, rect: zoomedSheet)
                            renderer.drawRooms(context: context, rect: zoomedSheet)
                            renderer.drawZones(context: context, rect: zoomedSheet)
                            renderer.drawCutouts(context: context, rect: zoomedSheet)
                            renderer.drawAccessPoints(context: context, rect: zoomedSheet)
                            renderer.drawCalibration(context: context, rect: zoomedSheet)
                        }
                        .allowsHitTesting(false)
                        .task(id: request.key) {
                            // Build the grid once per request key on a background
                            // task. The previous streaming loop restarted on every
                            // key change and could end up publishing nothing, which
                            // left the plan without any heat at all.
                            heatGrid = nil
                            heatBuildTask?.cancel()
                            let task = Task.detached(priority: .userInitiated) {
                                request.build(isCancelled: { Task.isCancelled })
                            }
                            heatBuildTask = task
                            let built = await task.value
                            guard !Task.isCancelled, !task.isCancelled else { return }
                            heatGrid = built
                            // The window comes from what the layer actually
                            // measured, not from cells extrapolated into a far
                            // corner. Predictive layers have no point values,
                            // so their grid is the only source.
                            let values =
                                mode == .predictive
                                ? built.cells.compactMap { $0 }
                                : heatSamples.compactMap {
                                    SurveyHeatLayer.measuredValue(
                                        $0, layer: heatLayer,
                                        requirement: survey.requirement)
                                }
                            heatScale = heatLayer.scale(from: values)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityChartDescriptor(
                            SurveyHeatmapDescriptor(
                                grid: heatGrid, layer: heatLayer,
                                sampleCount: heatSamples.count, wallCount: survey.walls.count,
                                networkName: selectedNetwork?.displaySSID)
                        )
                        .accessibilityLabel(String(localized: "Floor plan heatmap"))
                        .accessibilityValue(
                            String(
                                format: String(localized: "%lld samples, %lld walls, %@"),
                                heatSamples.count, survey.walls.count,
                                selectedNetwork?.displaySSID ?? String(localized: "all networks")))
                        if let hoveredCell {
                            Text(hoveredCell.text)
                                .font(.caption2.monospacedDigit())
                                .padding(.horizontal, DesignToken.Spacing.small)
                                .padding(.vertical, DesignToken.Spacing.tight)
                                .appCardSurface(radius: Theme.Radius.control)
                                .position(
                                    x: min(
                                        max(hoveredCell.point.x, 70),
                                        max(sheet.width - 70, 70)),
                                    y: min(
                                        max(hoveredCell.point.y - 18, 16),
                                        max(sheet.height - 16, 16))
                                )
                                .allowsHitTesting(false)
                        }

                        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                            Text(selectedNetwork?.displaySSID ?? String(localized: "All networks"))
                                .font(Theme.Typography.captionEmphasis)
                            HStack(spacing: Theme.Spacing.small) {
                                Text("Points") + Text(verbatim: " \(heatSamples.count)")
                                Text("Walls") + Text(verbatim: " \(survey.walls.count)")
                                Text("Rooms") + Text(verbatim: " \(survey.obstacles.count)")
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                            if heatGrid == nil,
                                !heatSamples.isEmpty
                                    || (mode == .predictive && !survey.accessPoints.isEmpty)
                            {
                                Text("Computing coverage…")
                                    .font(.caption2)
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .padding(DesignToken.Spacing.small)
                        .appCardSurface(radius: Theme.Radius.control)
                        .padding(DesignToken.Spacing.small)

                        if heatSamples.isEmpty, mode != .predictive {
                            VStack(spacing: DesignToken.Spacing.tight) {
                                Image(systemName: mode.icon)
                                    .font(Theme.Typography.leadingGlyph)
                                    .foregroundColor(.accentColor)
                                Text(mode.hint)
                                    .font(Theme.Typography.captionEmphasis)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: 260)
                                Text(
                                    captureNetwork?.displaySSID
                                        ?? String(localized: "Start a Wi-Fi scan first")
                                )
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, DesignToken.Spacing.large)
                            .padding(.vertical, DesignToken.Spacing.medium)
                            .appCardSurface()
                            .position(x: sheet.midX, y: sheet.midY)
                            .allowsHitTesting(false)
                        }
                    }
                    .frame(width: sheet.width, height: sheet.height)
                    .clipped()
                    .position(x: rect.midX, y: rect.midY)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                // A drag pans the plan instead of doing
                                // nothing: before this, the gesture swallowed
                                // every drag and the map could not be moved.
                                if panStart == nil { panStart = planPan }
                                let base = panStart ?? .zero
                                planPan = viewport.clampedPan(
                                    CGSize(
                                        width: base.width + value.translation.width,
                                        height: base.height + value.translation.height),
                                    in: geo.size)
                            }
                            .onEnded { value in
                                panStart = nil
                                guard abs(value.translation.width) < 4,
                                    abs(value.translation.height) < 4
                                else { return }
                                if let point = viewport.normalized(value.location) {
                                    surveyTap(at: point)
                                }
                            }
                    )
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase else {
                            hoveredCell = nil
                            return
                        }
                        guard let point = viewport.normalized(location) else {
                            hoveredCell = nil
                            return
                        }
                        updateHover(at: point, viewport: viewport)
                        guard mode == .walk else { return }
                        let now = Date()
                        guard now.timeIntervalSince(lastWalkSample) >= 0.8 else { return }
                        guard let network = captureNetwork else { return }
                        lastWalkSample = now
                        survey.addSample(
                            x: Double(point.x), y: Double(point.y), network: network,
                            neighborCount: neighborCount(for: network),
                            secondarySignalDbm: secondarySignal(for: network),
                            coChannelNeighbors: coChannelNeighbors(for: network),
                            channelUtilization: channelUtilization(for: network))
                    }
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let base = zoomStart ?? planZoom
                                if zoomStart == nil { zoomStart = planZoom }
                                planZoom = min(
                                    max(base * value, SurveyPlanViewport.zoomRange.lowerBound),
                                    SurveyPlanViewport.zoomRange.upperBound)
                                if planZoom <= 1 { planPan = .zero }
                                panStart = nil
                            }
                            .onEnded { _ in zoomStart = nil }
                    )
                }
                .overlay {
                    // Two-finger scrolling never reaches a SwiftUI gesture, so
                    // the plan could only be moved with a mouse drag and only
                    // after zooming. The catcher pans it like a scroll view.
                    PlanScrollCatcher { delta in
                        planPan = viewport.clampedPan(
                            CGSize(
                                width: planPan.width + delta.width,
                                height: planPan.height + delta.height),
                            in: geo.size)
                    }
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: Theme.Spacing.small) {
                        planZoomControls().fixedSize()
                        SurveyLegendBar(
                            heatLayer: $heatLayer,
                            showsHeatmap: $showsHeatmap,
                            heatOpacity: $heatOpacity,
                            heatScale: effectiveHeatScale,
                            isPredictive: mode == .predictive,
                            availability: heatAvailability,
                            requirement: survey.requirement,
                            manualRange: manualHeatRangeBinding,
                            phyStandards: presentPhyStandards,
                            bandScope: bandScope)
                    }
                    .padding(Theme.Spacing.small)
                }
                .clipped()
            }
        }
    }

    /// Zoom buttons, so the plan can be navigated without a trackpad pinch and
    /// always has a way back to the fitted view.
    private func planZoomControls() -> some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            AppIconButton(systemImage: "minus.magnifyingglass", label: "Zoom out") {
                planZoom = max(SurveyPlanViewport.zoomRange.lowerBound, planZoom / 1.25)
                if planZoom <= 1 { planPan = .zero }
            }
            .disabled(planZoom <= SurveyPlanViewport.zoomRange.lowerBound)
            Text(verbatim: "\(Int(planZoom * 100))%")
                .font(.caption2.monospacedDigit())
                .frame(width: 38)
            AppIconButton(systemImage: "plus.magnifyingglass", label: "Zoom in") {
                planZoom = min(SurveyPlanViewport.zoomRange.upperBound, planZoom * 1.25)
            }
            .disabled(planZoom >= SurveyPlanViewport.zoomRange.upperBound)
            AppIconButton(systemImage: "arrow.counterclockwise", label: "Reset view") {
                planZoom = 1
                planPan = .zero
            }
            .disabled(planZoom == 1 && planPan == .zero)
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .appCardSurface(radius: Theme.Radius.control)
        .help("Drag the plan to move it; pinch or use these buttons to zoom")
    }

    /// Records a tap on the plan. `SpatialTapGesture` is the supported way to
    /// get the click position; the location closure of `onTapGesture` stopped
    /// arriving on current macOS, which left the plan unclickable and the
    /// heatmap without any samples.
    /// Formats the cell under the pointer and stores it only when the cell
    /// changed, so a mouse move inside one cell costs nothing.
    private func updateHover(at point: CGPoint, viewport: SurveyPlanViewport) {
        guard showsHeatmap, let grid = heatGrid else {
            hoveredCell = nil
            return
        }
        let column = min(max(Int(point.x * CGFloat(grid.columns)), 0), grid.columns - 1)
        let row = min(max(Int(point.y * CGFloat(grid.rows)), 0), grid.rows - 1)
        guard hoveredCell?.column != column || hoveredCell?.row != row else { return }
        let value =
            grid[column, row].map { heatLayer.reading($0) }
            ?? String(localized: "No measurement")
        let rect = SurveyHeatGeometry.rect(
            column: column, row: row, in: viewport.zoomedSheet,
            columns: grid.columns, rows: grid.rows)
        hoveredCell = HoveredHeatCell(
            column: column, row: row, text: "\(heatLayer.title): \(value)",
            point: CGPoint(x: rect.midX, y: rect.midY))
    }

    private func surveyTap(at point: CGPoint) {
        let x = Double(point.x)
        let y = Double(point.y)
        if mode == .calibrate {
            calibrationPoints.append(SurveyPoint(x: x, y: y))
            if calibrationPoints.count == 2 {
                finishCalibration()
            }
            return
        }
        if mode == .predictive {
            let network = captureNetwork
            survey.addAccessPoint(
                x: x, y: y,
                band: network?.band.label ?? "5GHz",
                channel: network?.channel ?? 36,
                pattern: antennaPattern, headingDegrees: antennaHeading,
                name: network.map { $0.apName ?? $0.displaySSID }
            )
            return
        }
        if mode == .cutout {
            cutoutPoints.append(SurveyPoint(x: x, y: y))
            return
        }
        if mode == .zone {
            zonePoints.append(SurveyPoint(x: x, y: y))
            survey.statusMessage = String(
                format: String(localized: "Zone vertices: %lld. Finish Zone when ready."),
                zonePoints.count)
            return
        }
        if mode == .room {
            roomPoints.append(SurveyPoint(x: x, y: y))
            survey.statusMessage = String(
                format: String(localized: "Room vertices: %lld. Finish Room when ready."),
                roomPoints.count)
            return
        }
        if mode == .wall {
            if let start = pendingWallStart {
                survey.addWall(
                    x1: Double(start.x), y1: Double(start.y), x2: x, y2: y,
                    material: wallMaterial)
                pendingWallStart = nil
            } else {
                pendingWallStart = CGPoint(x: x, y: y)
                survey.statusMessage = String(
                    localized: "Wall start set. Click the second point.")
            }
            return
        }
        guard let network = captureNetwork else {
            // A silent no-op here looked like a broken plan: the user clicked
            // and nothing at all happened.
            survey.statusMessage = String(
                localized:
                    "No network captured yet. Start a Wi-Fi scan in the analyzer, then click the plan.")
            return
        }
        survey.addSample(
            x: x, y: y, network: network, neighborCount: neighborCount(for: network),
            secondarySignalDbm: secondarySignal(for: network),
            coChannelNeighbors: coChannelNeighbors(for: network),
            channelUtilization: channelUtilization(for: network))
    }

    /// Other BSSIDs the current scan hears at or above -70 dBm. Measured at the
    /// point, unlike the predictive AP count that comes from placed radios.
    private func neighborCount(for network: NetworkModel) -> Int {
        analyzer.networks.filter {
            $0.bssid != network.bssid
                && $0.signal >= SurveyHeatLayer.apCountThresholdDbm
        }.count
    }

    /// The strongest other BSSID in the same scan. It is a measured level, not
    /// a count: the second radio is often the one a client may roam to.
    private func secondarySignal(for network: NetworkModel) -> Int? {
        analyzer.networks.filter { $0.bssid != network.bssid }.map(\.signal).max()
    }

    /// Other BSSIDs on the serving radio's own channel. Two radios on channel 36
    /// share airtime even when both read -45 dBm, which the level map cannot
    /// show. Nil when the serving radio's channel is unknown.
    private func coChannelNeighbors(for network: NetworkModel) -> Int? {
        guard network.channel > 0 else { return nil }
        return analyzer.networks.filter {
            $0.bssid != network.bssid && $0.channel == network.channel
                && $0.signal >= SurveyHeatLayer.coChannelThresholdDbm
        }.count
    }

    /// Estimated airtime load on the serving channel from the other radios in
    /// the same scan. The model lives in `SurveyChannelUtilization`, so the
    /// stored number and its tests read the same rule.
    private func channelUtilization(for network: NetworkModel) -> Int? {
        let neighbors = analyzer.networks
            .filter { $0.bssid != network.bssid }
            .map { SurveyChannelNeighbor(channel: $0.channel, rssi: $0.signal) }
        return SurveyChannelUtilization.percent(
            channel: network.channel, neighbors: neighbors)
    }

    private func onboardingStep(
        icon: String, title: LocalizedStringKey, detail: LocalizedStringKey
    ) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                Image(systemName: icon)
                    .font(Theme.Typography.leadingGlyph)
                    .foregroundColor(.accentColor)
                Text(title)
                    .font(Theme.Typography.captionEmphasis)
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func finishCalibration() {
        let first = calibrationPoints[0]
        let second = calibrationPoints[1]
        let distance = hypot(second.x - first.x, second.y - first.y)
        guard distance > 0 else {
            calibrationPoints = []
            return
        }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 22))
        field.placeholderString = String(localized: "metres")
        let alert = NSAlert()
        alert.messageText = String(localized: "Calibrate plan scale")
        alert.informativeText = String(
            localized: "Enter the real-world distance between the two points.")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Apply"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn,
            let meters = Double(field.stringValue.replacingOccurrences(of: ",", with: "."))
        {
            survey.calibrateScale(realMeters: meters, normalizedDistance: distance)
        }
        calibrationPoints = []
        mode = .sample
    }

    private func finishRoom() {
        guard roomPoints.count >= 3 else { return }
        survey.addObstacle(points: roomPoints)
        roomPoints = []
        mode = .sample
    }

    private func finishCutout() {
        guard cutoutPoints.count >= 3 else { return }
        survey.addCutout(points: cutoutPoints)
        cutoutPoints = []
        mode = .sample
    }

    /// Asks for a name once the shape is closed, because the zone name is what
    /// the report prints.
    private func finishZone() {
        guard zonePoints.count >= 3 else { return }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = String(
            format: String(localized: "Zone %lld"), survey.project.zones.count + 1)
        let alert = NSAlert()
        alert.messageText = String(localized: "Name this zone")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Create"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let confirmed = alert.runModal() == .alertFirstButtonReturn
        if confirmed {
            survey.addZone(points: zonePoints, name: field.stringValue)
        }
        zonePoints = []
        mode = .sample
    }

    /// The imported image's height/width, so the plan size in metres matches
    /// what is drawn. Nil for a blank plan.
    private var planImageAspect: Double? {
        guard let image = survey.floorPlanImage, image.size.width > 0 else { return nil }
        return Double(image.size.height / image.size.width)
    }

    /// The drawable sheet. An imported floor plan keeps its own aspect ratio so
    /// rooms are not distorted; a hand-drawn plan fills the whole pane, because
    /// it is a metre grid rather than a photograph and used to sit in the middle
    /// of the workspace as a square with empty bands on both sides.
    private func fittedRect(in size: CGSize) -> CGRect {
        SurveyHeatGeometry.fittedRect(
            imageSize: survey.floorPlanImage?.size, in: CGRect(origin: .zero, size: size))
    }

}

/// One heat cell under the pointer, with its value already formatted. Kept
/// Equatable so moving inside the same cell does not re-render the plan.
private struct HoveredHeatCell: Equatable {
    let column: Int
    let row: Int
    let text: String
    let point: CGPoint
}

/// VoiceOver audio graph for the floor-plan heatmap. The plan is drawn in
/// `Canvas`, so without this the heat layer is inaudible: the descriptor
/// sweeps one value per horizontal band of the plan, top to bottom, and the
/// pitch follows the reading. Cells with no measurement are gaps in the
/// graph, never zeros.
private struct SurveyHeatmapDescriptor: AXChartDescriptorRepresentable {
    let grid: SurveyHeatGrid?
    let layer: SurveyHeatLayer
    let sampleCount: Int
    let wallCount: Int
    let networkName: String?

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = grid?.accessibilityPoints(layer: layer) ?? []
        let lower = layer.fixedScale?.lower ?? (layer.clampsToDbmRange ? -100 : 0)
        let upper = layer.fixedScale?.upper ?? (layer.clampsToDbmRange ? -20 : 100)
        let yAxis = AXNumericDataAxisDescriptor(
            title: layer.title,
            range: lower...upper,
            gridlinePositions: []
        ) { value in "\(Int(value.rounded())) \(layer.unit)".trimmingCharacters(in: .whitespaces) }
        let xAxis = AXNumericDataAxisDescriptor(
            title: String(localized: "Row"),
            range: 0...1,
            gridlinePositions: []
        ) { _ in "" }
        let title = String(localized: "Floor plan heatmap")
        let valueText = String(
            format: String(localized: "%lld samples, %lld walls, %@"),
            sampleCount, wallCount,
            networkName ?? String(localized: "all networks"))
        return AXChartDescriptor(
            title: title,
            summary: valueText,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: title,
                    isContinuous: true,
                    dataPoints: points.map { point in
                        AXDataPoint(
                            x: point.position,
                            y: point.value,
                            label: layer.reading(Int(point.value.rounded())))
                    })
            ])
    }
}
