import LanFiCore
import SwiftUI
import AppKit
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
    @State private var lastWalkSample = Date.distantPast
    @State private var showReportSettings = false
    @AppStorage(AppSettingsKey.surveyHeatmapDetail.rawValue) private var heatmapDetail = "balanced"
    @State private var show3DFloors = false
    @State private var calibrationPoints: [SurveyPoint] = []
    @State private var showingClearConfirm = false
    @State private var showingBlankPlan = false
    @State private var showingPlanning = false
    @State private var showingMap = false
    @State private var heatGrid: HeatGridCache.Grid?
    @State private var heatScale = HeatPalette.Scale.standard
    @State private var heatLayer: SurveyHeatLayer = .signal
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
        .background(Color(nsColor: .windowBackgroundColor))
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
        .alert("Clear all survey points?", isPresented: $showingClearConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Points", role: .destructive) { survey.clearSamples() }
        } message: {
            Text("Walls, rooms and predictive access points stay in place.")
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
                        samples: displayedSamples)
                }
                Button(String(localized: "All floors")) {
                    survey.exportAllFloorsPDF(
                        networkName: selectedNetwork?.displaySSID ?? "All networks")
                }
            }
            Button(String(localized: "Report"), systemImage: "doc.badge.gearshape") {
                showReportSettings = true
            }
            Divider()
            Button(String(localized: "Clear Points"), role: .destructive) {
                survey.clearSamples()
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
            Divider()
            Button(String(localized: "Draw Room"), systemImage: "rectangle.dashed") {
                select(.room)
            }
            .disabled(mode == .room)
            Button(String(localized: "Finish Room")) { finishRoom() }
                .disabled(roomPoints.count < 3)
            Button(String(localized: "Clear Rooms"), role: .destructive) {
                survey.clearObstacles()
                roomPoints = []
            }
            .disabled(survey.obstacles.isEmpty)
            Button(String(localized: "Finish Cutout")) { finishCutout() }
                .disabled(cutoutPoints.count < 3)
            Button(String(localized: "Clear Cutouts"), role: .destructive) {
                survey.clearCutouts()
                cutoutPoints = []
            }
            .disabled(survey.cutouts.isEmpty)
            Button(String(localized: "Clear Predictive APs"), role: .destructive) {
                survey.clearAccessPoints()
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
                survey.clearWalls()
                pendingWallStart = nil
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
                        .font(.caption.weight(.semibold))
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
                        .font(.title2.bold())
                    Text(
                        "Import a floor plan, record signal strength around the space, and see a continuous coverage heatmap."
                    )
                    .font(.callout)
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
                let cell: CGFloat =
                    heatmapDetail == "fast" ? 8 : (heatmapDetail == "high" ? 4 : 6)
                let columns = max(1, Int(sheet.width / cell))
                let rows = max(1, Int(sheet.height / cell))
                let planWidthMeters = survey.project.planWidthMeters ?? 12
                let planHeightMeters = resolvedPlanHeightMeters
                let throughputCurve = SurveyThroughputCurve.build(
                    from: displayedSamples, band: selectedNetwork?.band)
                let request = SurveyHeatmapRequest(
                    columns: columns, rows: rows, cellSize: Double(cell),
                    pixelWidth: Double(sheet.width), pixelHeight: Double(sheet.height),
                    samples: displayedSamples, walls: survey.walls,
                    obstacles: survey.obstacles, accessPoints: survey.accessPoints,
                    predictiveMode: mode == .predictive,
                    // Must match `fittedRect` and `drawPlanGrid`, or the
                    // predicted coverage is drawn at the wrong scale.
                    planWidthMeters: planWidthMeters,
                    planHeightMeters: planHeightMeters,
                    calibrationDb: calibrationOffset,
                    cutouts: survey.project.cutouts,
                    layer: heatLayer,
                    throughputCurve: throughputCurve
                )
                ZStack {
                    Color(nsColor: .underPageBackgroundColor)
                    ZStack(alignment: .topLeading) {
                        if let image = survey.floorPlanImage {
                            Image(nsImage: image)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: sheet.width, height: sheet.height)
                                .clipped()
                        }
                        Canvas { context, _ in
                            let renderer = SurveyPlanRenderer(
                                project: survey.project, samples: displayedSamples,
                                planWidthMeters: planWidthMeters,
                                planHeightMeters: planHeightMeters,
                                calibrationDb: calibrationOffset,
                                isPredictive: mode == .predictive, planZoom: planZoom,
                                heatLayer: heatLayer, pendingWallStart: pendingWallStart,
                                roomPoints: roomPoints, cutoutPoints: cutoutPoints,
                                calibrationPoints: calibrationPoints)
                            if survey.floorPlanImage == nil {
                                renderer.drawPlanGrid(context: context, rect: sheet)
                            }
                            if let heatGrid {
                                renderer.drawHeatGrid(
                                    context: context, rect: sheet, grid: heatGrid, cell: cell,
                                    scale: heatScale)
                            }
                            for sample in displayedSamples {
                                let point = CGPoint(
                                    x: sheet.minX + sample.x * sheet.width,
                                    y: sheet.minY + sample.y * sheet.height
                                )
                                renderer.drawSample(
                                    context: context, at: point,
                                    rssi: SurveyHeatLayer.measuredValue(sample, layer: heatLayer),
                                    scale: heatScale)
                            }
                            if survey.requirement.isEnabled,
                                let validation = SurveyValidator.evaluate(
                                    samples: displayedSamples,
                                    requirement: survey.requirement)
                            {
                                for failure in validation.failures {
                                    drawFailureRing(
                                        context: context, rect: sheet, failure: failure)
                                }
                            }
                            renderer.drawWalls(context: context, rect: sheet)
                            renderer.drawRooms(context: context, rect: sheet)
                            renderer.drawCutouts(context: context, rect: sheet)
                            renderer.drawAccessPoints(context: context, rect: sheet)
                            renderer.drawCalibration(context: context, rect: sheet)
                        }
                        .allowsHitTesting(false)
                        .task(id: request.key) {
                            // Build the grid once per request key on a background
                            // task. The previous streaming loop restarted on every
                            // key change and could end up publishing nothing, which
                            // left the plan without any heat at all.
                            heatGrid = nil
                            let built = await Task.detached(priority: .userInitiated) {
                                request.build()
                            }.value
                            guard !Task.isCancelled else { return }
                            heatGrid = built
                            heatScale =
                                heatLayer.fixedScale
                                ?? HeatPalette.measured(
                                    built.cells.compactMap { $0 },
                                    clampToDbm: heatLayer.clampsToDbmRange)
                        }
                        .accessibilityLabel(String(localized: "Floor plan heatmap"))
                        .accessibilityValue(
                            String(
                                format: String(localized: "%lld samples, %lld walls, %@"),
                                displayedSamples.count, survey.walls.count,
                                selectedNetwork?.displaySSID ?? String(localized: "all networks")))

                        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                            Text(selectedNetwork?.displaySSID ?? "All networks")
                                .font(.caption.bold())
                            Text(
                                "\(displayedSamples.count) points · \(survey.walls.count) walls · \(survey.obstacles.count) rooms"
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            Text(survey.statusMessage)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                                .frame(maxWidth: 260, alignment: .leading)
                            if heatGrid == nil,
                                !displayedSamples.isEmpty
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

                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                SurveyLegendBar(
                                    heatLayer: $heatLayer, heatScale: heatScale,
                                    isPredictive: mode == .predictive,
                                    requirementEnabled: survey.requirement.isEnabled)
                            }
                        }
                        .padding(DesignToken.Spacing.small)

                        if displayedSamples.isEmpty, mode != .predictive {
                            VStack(spacing: DesignToken.Spacing.tight) {
                                Image(systemName: mode.icon)
                                    .font(.title3)
                                    .foregroundColor(.accentColor)
                                Text(mode.hint)
                                    .font(.caption.weight(.semibold))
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
                    .scaleEffect(planZoom, anchor: .center)
                    .offset(planPan)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                // A drag pans the plan instead of doing
                                // nothing: before this, the gesture swallowed
                                // every drag and the map could not be moved.
                                if panStart == nil { panStart = planPan }
                                let base = panStart ?? .zero
                                planPan = clampPlanPan(
                                    CGSize(
                                        width: base.width
                                            + value.translation.width * planZoom,
                                        height: base.height
                                            + value.translation.height * planZoom),
                                    size: geo.size, sheet: sheet)
                            }
                            .onEnded { value in
                                panStart = nil
                                guard abs(value.translation.width) < 4,
                                    abs(value.translation.height) < 4
                                else { return }
                                surveyTap(
                                    at: CGPoint(
                                        x: min(max(value.location.x, 0), sheet.width),
                                        y: min(max(value.location.y, 0), sheet.height)),
                                    in: sheet)
                            }
                    )
                    .onContinuousHover { phase in
                        guard mode == .walk, phase != .ended else { return }
                        guard case .active(let location) = phase else { return }
                        guard sheet.width > 0, sheet.height > 0 else { return }
                        let now = Date()
                        guard now.timeIntervalSince(lastWalkSample) >= 0.8 else { return }
                        guard let network = captureNetwork else { return }
                        lastWalkSample = now
                        survey.addSample(
                            x: Double(location.x / sheet.width),
                            y: Double(location.y / sheet.height),
                            network: network
                        )
                    }
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let base = zoomStart ?? planZoom
                                if zoomStart == nil { zoomStart = planZoom }
                                planZoom = min(max(base * value, 0.6), 6)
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
                        planPan = clampPlanPan(
                            CGSize(
                                width: planPan.width + delta.width,
                                height: planPan.height + delta.height),
                            size: geo.size, sheet: sheet)
                    }
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    planZoomControls()
                        .padding(DesignToken.Spacing.small)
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
                planZoom = max(0.6, planZoom / 1.25)
                if planZoom <= 1 { planPan = .zero }
            }
            Text(verbatim: "\(Int(planZoom * 100))%")
                .font(.caption2.monospacedDigit())
                .frame(width: 38)
            AppIconButton(systemImage: "plus.magnifyingglass", label: "Zoom in") {
                planZoom = min(6, planZoom * 1.25)
            }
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

    /// Keeps the drawn sheet reachable: at 1× the plan already fits and does
    /// not move, above that the pan stops at the plan's own edges.
    private func clampPlanPan(_ pan: CGSize, size: CGSize, sheet: CGRect) -> CGSize {
        let limitX = max(0, (sheet.width * planZoom - size.width) / 2)
        let limitY = max(0, (sheet.height * planZoom - size.height) / 2)
        return CGSize(
            width: min(max(pan.width, -limitX), limitX),
            height: min(max(pan.height, -limitY), limitY))
    }

    /// Records a tap on the plan. `SpatialTapGesture` is the supported way to
    /// get the click position; the location closure of `onTapGesture` stopped
    /// arriving on current macOS, which left the plan unclickable and the
    /// heatmap without any samples.
    private func surveyTap(at location: CGPoint, in rect: CGRect) {
        guard rect.contains(location), rect.width > 0, rect.height > 0 else { return }
        let x = Double((location.x - rect.minX) / rect.width)
        let y = Double((location.y - rect.minY) / rect.height)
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
        survey.addSample(x: x, y: y, network: network)
    }

    private func onboardingStep(
        icon: String, title: LocalizedStringKey, detail: LocalizedStringKey
    ) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(.accentColor)
                Text(title)
                    .font(.caption.weight(.semibold))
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

    /// Interpolates one grid cell. Predictive mode (placed access points)
    /// takes precedence over measured samples, matching the previous
    /// drawing behaviour.
    /// The neutral grey of "no measurement here", distinct from every colour on
    /// the dBm ramp.
    /// 1 next to a sample, falling smoothly to 0 around eight metres away.
    /// Height of the plan in metres. The width is the calibrated scale, so an
    /// imported image contributes its own aspect ratio and a blank plan falls
    /// back to its default footprint. Coverage prediction needs it because the
    /// plan is stretched across the whole pane: one X unit and one Y unit are
    /// not the same number of metres unless the plan is square.
    private var resolvedPlanHeightMeters: Double {
        if let height = survey.project.planHeightMeters { return height }
        let width = survey.project.planWidthMeters ?? 12
        if let image = survey.floorPlanImage, image.size.width > 0 {
            return width * Double(image.size.height / image.size.width)
        }
        return max(4, width * 0.7)
    }

    /// The drawable sheet. An imported floor plan keeps its own aspect ratio so
    /// rooms are not distorted; a hand-drawn plan fills the whole pane, because
    /// it is a metre grid rather than a photograph and used to sit in the middle
    /// of the workspace as a square with empty bands on both sides.
    private func fittedRect(in size: CGSize) -> CGRect {
        if let image = survey.floorPlanImage, image.size.width > 0, image.size.height > 0 {
            let scale = min(size.width / image.size.width, size.height / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            return CGRect(
                x: (size.width - width) / 2, y: (size.height - height) / 2,
                width: width, height: height)
        }
        return CGRect(origin: .zero, size: size)
    }

    /// One-metre grid for hand-drawn plans, with a label every two metres.
    /// Nil means the point has no reading for the painted layer, so the dot
    /// marks where a sample is without claiming a colour for it.
}
