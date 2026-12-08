import SwiftUI

/// Three heatmaps side by side, one per band, from the same walk. The band
/// scope on the main plan answers "what does 5 GHz look like"; this answers
/// "where do the bands differ", which one blended map cannot show.
struct SurveyBandComparisonView: View {
    let project: SurveyProject
    let samples: [SurveySample]
    let floorPlan: NSImage?
    let layer: SurveyHeatLayer
    let requirement: SurveyRequirement
    var radiusMeters: Double = SurveyHeatConfidence.radiusMeters

    @Environment(\.dismiss) private var dismiss

    private var unlabelledCount: Int {
        samples.filter { $0.band == nil }.count
    }

    private var planMeters: (width: Double, height: Double) {
        project.planMeters(imageAspectRatio: imageAspect)
    }

    private var imageAspect: Double? {
        guard let floorPlan, floorPlan.size.width > 0 else { return nil }
        return Double(floorPlan.size.height / floorPlan.size.width)
    }

    private var planAspect: CGFloat {
        CGFloat(planMeters.height / max(planMeters.width, 1))
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(
                icon: "chart.bar.doc.horizontal",
                title: "Compare bands",
                subtitle: "The same walk split into 2.4, 5 and 6 GHz."
            ) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                ForEach(SurveyBandComparison.summaries(samples: samples)) { summary in
                    SurveyBandPanel(
                        summary: summary,
                        bandSamples: summary.scope.filter(samples),
                        project: project,
                        floorPlan: floorPlan,
                        layer: layer,
                        requirement: requirement,
                        radiusMeters: radiusMeters,
                        planWidth: planMeters.width,
                        planHeight: planMeters.height,
                        planAspect: planAspect)
                }
            }
            .padding(DesignToken.Spacing.medium)
            if unlabelledCount > 0 {
                Text("Points without a recorded band are not shown here.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.bottom, DesignToken.Spacing.small)
            }
        }
        .frame(minWidth: 900, minHeight: 620)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct SurveyBandPanel: View {
    let summary: SurveyBandSummary
    let bandSamples: [SurveySample]
    let project: SurveyProject
    let floorPlan: NSImage?
    let layer: SurveyHeatLayer
    let requirement: SurveyRequirement
    let radiusMeters: Double
    let planWidth: Double
    let planHeight: Double
    let planAspect: CGFloat

    @State private var grid: SurveyHeatGrid?
    @State private var scale = HeatPalette.Scale.standard

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text(summary.scope.title)
                    .font(Theme.Typography.cardTitle)
                Spacer()
                Text("\(summary.sampleCount) pts")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
            }
            GeometryReader { geo in
                let request = request(size: geo.size)
                ZStack {
                    if let floorPlan {
                        Image(nsImage: floorPlan)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Color(nsColor: .controlBackgroundColor)
                    }
                    Canvas { context, size in
                        let rect = CGRect(origin: .zero, size: size)
                        let renderer = SurveyPlanRenderer(
                            project: project,
                            samples: bandSamples,
                            planWidthMeters: planWidth,
                            planHeightMeters: planHeight,
                            calibrationDb: 0,
                            isPredictive: false,
                            heatLayer: layer,
                            pendingWallStart: nil,
                            roomPoints: [],
                            cutoutPoints: [],
                            calibrationPoints: [])
                        if let grid {
                            renderer.drawHeatGrid(
                                context: context, rect: rect, grid: grid, scale: scale,
                                opacity: 0.5, confidenceRadiusMeters: radiusMeters)
                        }
                        renderer.drawWalls(context: context, rect: rect)
                        renderer.drawRooms(context: context, rect: rect)
                        renderer.drawCutouts(context: context, rect: rect)
                        renderer.drawAccessPoints(context: context, rect: rect)
                        for sample in bandSamples {
                            let point = CGPoint(
                                x: rect.minX + sample.x * rect.width,
                                y: rect.minY + sample.y * rect.height)
                            renderer.drawSample(
                                context: context, at: point,
                                rssi: SurveyHeatLayer.measuredValue(
                                    sample, layer: layer, requirement: requirement),
                                scale: scale)
                        }
                        if requirement.isEnabled,
                            let report = SurveyValidator.evaluate(
                                samples: bandSamples, requirement: requirement)
                        {
                            for failure in report.failures {
                                let point = CGPoint(
                                    x: rect.minX + failure.x * rect.width,
                                    y: rect.minY + failure.y * rect.height)
                                context.stroke(
                                    Path(
                                        ellipseIn: CGRect(
                                            x: point.x - 6, y: point.y - 6, width: 12,
                                            height: 12)),
                                    with: .color(AppPalette.danger), lineWidth: Theme.Stroke.emphasis)
                            }
                        }
                    }
                    if summary.sampleCount == 0 {
                        Text("No points on this band")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(DesignToken.Spacing.small)
                            .appCardSurface(radius: Theme.Radius.control)
                    }
                }
                .task(id: request.key) {
                    grid = nil
                    let built = await Task.detached(priority: .userInitiated) {
                        request.build()
                    }.value
                    guard !Task.isCancelled else { return }
                    grid = built
                    scale = layer.scale(
                        from: bandSamples.compactMap {
                            SurveyHeatLayer.measuredValue(
                                $0, layer: layer, requirement: requirement)
                        })
                }
            }
            .aspectRatio(1 / max(planAspect, 0.01), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .strokeBorder(DesignToken.Surface.cardStroke)
            )
            Text(summary.detail)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(
                layer.legendStyle == .ramp
                    ? "\(Int(scale.lower)) → \(Int(scale.upper)) \(layer.unit)"
                    : layer.title
            )
            .font(.caption2.monospacedDigit())
            .foregroundColor(.secondary)
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface()
    }

    private func request(size: CGSize) -> SurveyHeatmapRequest {
        let cell = 6.0
        return SurveyHeatmapRequest(
            columns: max(1, Int(size.width / cell)),
            rows: max(1, Int(size.height / cell)),
            cellSize: cell,
            pixelWidth: Double(size.width),
            pixelHeight: Double(size.height),
            samples: bandSamples,
            walls: project.walls,
            obstacles: project.obstacles,
            accessPoints: project.accessPoints,
            predictiveMode: false,
            planWidthMeters: planWidth,
            planHeightMeters: planHeight,
            calibrationDb: SurveyCalibrationCalculator.compute(project: project)?.offsetDb ?? 0,
            cutouts: project.cutouts,
            layer: layer,
            throughputCurve: SurveyThroughputCurve.build(from: bandSamples),
            requirement: requirement)
    }
}
