import SwiftUI

/// Renders the current plan heatmap as a still image for PNG export. It uses
/// the same `SurveyPlanRenderer` and the same resolved scale as the live plan,
/// so the exported picture is what the user sees, without the interactive
/// controls.
struct SurveyHeatmapExportView: View {
    let floorPlan: NSImage?
    let project: SurveyProject
    let samples: [SurveySample]
    let layer: SurveyHeatLayer
    let predictive: Bool
    let requirement: SurveyRequirement
    let opacity: Double
    let scale: HeatPalette.Scale
    let grid: SurveyHeatGrid
    let planWidthMeters: Double
    let planHeightMeters: Double
    let size: CGSize
    var radiusMeters: Double = SurveyHeatConfidence.radiusMeters

    var body: some View {
        Canvas { context, canvasSize in
            let rect = CGRect(origin: .zero, size: canvasSize)
            context.fill(Path(rect), with: .color(Theme.Surface.panel))
            // The plan keeps its aspect ratio and the heat grid, walls and
            // points follow it, so the exported picture matches the live plan.
            let planRect = SurveyHeatGeometry.fittedRect(imageSize: floorPlan?.size, in: rect)
            if let floorPlan {
                context.draw(Image(nsImage: floorPlan), in: planRect)
            }
            let renderer = SurveyPlanRenderer(
                project: project,
                samples: samples,
                planWidthMeters: planWidthMeters,
                planHeightMeters: planHeightMeters,
                calibrationDb: 0,
                isPredictive: predictive,
                heatLayer: layer,
                pendingWallStart: nil,
                roomPoints: [],
                cutoutPoints: [],
                calibrationPoints: [])
            renderer.drawHeatGrid(
                context: context, rect: planRect, grid: grid, scale: scale, opacity: opacity,
                confidenceRadiusMeters: radiusMeters)
            renderer.drawWalls(context: context, rect: planRect)
            renderer.drawRooms(context: context, rect: planRect)
            renderer.drawCutouts(context: context, rect: planRect)
            renderer.drawAccessPoints(context: context, rect: planRect)
            for sample in samples {
                let point = CGPoint(
                    x: planRect.minX + sample.x * planRect.width,
                    y: planRect.minY + sample.y * planRect.height)
                renderer.drawSample(
                    context: context, at: point,
                    rssi: SurveyHeatLayer.measuredValue(
                        sample, layer: layer, requirement: requirement),
                    scale: scale)
            }
            if requirement.isEnabled,
                let validation = SurveyValidator.evaluate(
                    samples: samples, requirement: requirement)
            {
                for failure in validation.failures {
                    let point = CGPoint(
                        x: planRect.minX + failure.x * planRect.width,
                        y: planRect.minY + failure.y * planRect.height)
                    context.stroke(
                        Path(
                            ellipseIn: CGRect(
                                x: point.x - 7, y: point.y - 7, width: 14, height: 14)),
                        with: .color(AppPalette.danger), lineWidth: 2)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
