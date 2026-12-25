import AppKit
import Foundation
import SwiftUI

extension SurveyViewModel {
    /// Exports the heatmap layer that is on screen as a PNG, through the same
    /// renderer and scale rule as the live plan.
    @MainActor
    func exportHeatmapPNG(
        samples: [SurveySample], layer: SurveyHeatLayer, predictive: Bool,
        opacity: Double, radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        selectedAccessPointID: UUID? = nil, scaleOverride: HeatPalette.Scale? = nil
    ) {
        let panel = NSSavePanel()
        panel.title = String(localized: "Export heatmap")
        panel.nameFieldStringValue = "LanFi-Heatmap-\(project.name)-\(layer.rawValue).png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let size = exportSize()
        let layers = heatmapLayers(
            samples: samples, layer: layer, predictive: predictive, size: size,
            selectedAccessPointID: selectedAccessPointID)
        let content = SurveyHeatmapExportView(
            floorPlan: floorPlanImage,
            project: project,
            samples: samples,
            layer: layer,
            predictive: predictive,
            requirement: project.requirement,
            opacity: opacity,
            scale: scaleOverride ?? layers.scale,
            grid: layers.grid,
            planWidthMeters: layers.planWidth,
            planHeightMeters: layers.planHeight,
            size: size,
            radiusMeters: radiusMeters)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let image = renderer.nsImage,
            let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let png = bitmap.representation(using: .png, properties: [:])
        else {
            statusMessage = String(localized: "Could not render the heatmap.")
            return
        }
        writeExport(png, to: url, success: String(localized: "Saved heatmap: %@"))
    }

    /// Three-page PDF, one page per band, from the same exporter as the floor
}
