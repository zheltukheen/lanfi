import Foundation

/// Options for a vector export of the survey plan. The exporter itself takes
/// the built grid and the resolved scale, so it stays pure and a test can pin
/// every element without a view.
struct SurveySVGOptions: Equatable, Sendable {
    var size: CGSize
    var layer: SurveyHeatLayer = .signal
    var predictive: Bool = false
    var requirement: SurveyRequirement = .off
    var showsHeatmap: Bool = true
    var heatOpacity: Double = 0.5
    var radiusMeters: Double = SurveyHeatConfidence.radiusMeters
    var selectedAccessPointID: UUID? = nil
    /// The floor plan image's height/width, so confidence fades over the
    /// same distance as on screen.
    var imageAspectRatio: Double? = nil
    var includesFloorPlan: Bool = true
    var includesLegend: Bool = true
}

/// Writes the plan as SVG: the floor plan as an embedded image, and everything
/// LanFi draws on top (heat cells, rooms, cutouts, walls, samples, APs and the
/// requirement rings) as separate vector groups. That is the export an outside
/// tool can post-process, and it loses nothing when scaled.
enum SurveySVGExporter {
    static func svg(
        project: SurveyProject,
        samples: [SurveySample],
        floorPlanPNG: Data?,
        grid: SurveyHeatGrid,
        scale: HeatPalette.Scale,
        options: SurveySVGOptions
    ) -> String {
        let width = max(1, options.size.width)
        let height = max(1, options.size.height)
        var body: [String] = []

        body.append(
            """
            <svg xmlns="http://www.w3.org/2000/svg" width="\(number(width))" height="\(number(height))" viewBox="0 0 \(number(width)) \(number(height))">
            """)
        body.append("  <title>\(escape("LanFi survey plan"))</title>")
        body.append(
            "  <rect x=\"0\" y=\"0\" width=\"\(number(width))\" height=\"\(number(height))\" fill=\"#ffffff\"/>"
        )

        if options.includesFloorPlan, let floorPlanPNG, !floorPlanPNG.isEmpty {
            body.append("  <g id=\"floor-plan\">")
            body.append(
                "    <image x=\"0\" y=\"0\" width=\"\(number(width))\" height=\"\(number(height))\" href=\"data:image/png;base64,\(floorPlanPNG.base64EncodedString())\"/>"
            )
            body.append("  </g>")
        }

        if options.showsHeatmap {
            body.append(
                contentsOf: heatCells(
                    project: project, samples: samples, grid: grid, scale: scale,
                    options: options))
        }
        body.append(contentsOf: rooms(project: project, options: options))
        body.append(contentsOf: cutouts(project: project, options: options))
        body.append(contentsOf: walls(project: project, options: options))
        body.append(contentsOf: accessPoints(project: project, options: options))
        body.append(contentsOf: sampleDots(samples: samples, scale: scale, options: options))
        body.append(contentsOf: requirementRings(samples: samples, options: options))
        if options.includesLegend {
            body.append("  <g id=\"legend\">")
            body.append(
                "    <text x=\"12\" y=\"\(number(height - 12))\" font-family=\"Helvetica\" font-size=\"11\" fill=\"#444444\">\(escape(legend(scale: scale, options: options)))</text>"
            )
            body.append("  </g>")
        }
        body.append("</svg>")
        return body.joined(separator: "\n") + "\n"
    }

    // MARK: - Elements

    private static func heatCells(
        project: SurveyProject, samples: [SurveySample], grid: SurveyHeatGrid,
        scale: HeatPalette.Scale, options: SurveySVGOptions
    ) -> [String] {
        guard grid.columns > 0, grid.rows > 0 else { return [] }
        let rect = CGRect(origin: .zero, size: options.size)
        let cell = SurveyHeatGeometry.cellSize(
            rect: rect, columns: grid.columns, rows: grid.rows)
        var lines = ["  <g id=\"heat\">"]
        for row in 0..<grid.rows {
            for column in 0..<grid.columns {
                guard let value = grid[column, row] else { continue }
                let center = SurveyHeatGeometry.center(
                    column: column, row: row, columns: grid.columns, rows: grid.rows)
                if project.cutouts.contains(where: {
                    $0.contains(x: center.x, y: center.y)
                }) {
                    continue
                }
                let confidence =
                    options.predictive
                    ? 1
                    : SurveyHeatConfidence.value(
                        x: center.x, y: center.y, samples: samples,
                        planWidthMeters: max(
                            project.planMeters(imageAspectRatio: options.imageAspectRatio)
                                .width, 1),
                        planHeightMeters: project.planMeters(
                            imageAspectRatio: options.imageAspectRatio
                        ).height,
                        radius: options.radiusMeters)
                let opacity = options.heatOpacity * confidence
                guard opacity > 0.01 else { continue }
                let colour = colour(for: value, layer: options.layer, scale: scale)
                lines.append(
                    "    <rect x=\"\(number(CGFloat(column) * cell.width))\" y=\"\(number(CGFloat(row) * cell.height))\" width=\"\(number(cell.width))\" height=\"\(number(cell.height))\" fill=\"\(colour)\" fill-opacity=\"\(number(opacity))\"/>"
                )
            }
        }
        lines.append("  </g>")
        return lines
    }

    private static func rooms(project: SurveyProject, options: SurveySVGOptions) -> [String] {
        let polygons = project.obstacles.filter { $0.points.count >= 3 }
        guard !polygons.isEmpty else { return [] }
        var lines = ["  <g id=\"rooms\">"]
        for obstacle in polygons {
            let points = obstacle.points.map {
                "\(number($0.x * options.size.width)),\(number($0.y * options.size.height))"
            }.joined(separator: " ")
            lines.append(
                "    <polygon points=\"\(points)\" fill=\"#ff9900\" fill-opacity=\"0.14\" stroke=\"#ff9900\" stroke-opacity=\"0.7\" stroke-width=\"1.5\"/>"
            )
        }
        lines.append("  </g>")
        return lines
    }

    private static func cutouts(project: SurveyProject, options: SurveySVGOptions) -> [String] {
        let polygons = project.cutouts.filter { $0.points.count >= 3 }
        guard !polygons.isEmpty else { return [] }
        var lines = ["  <g id=\"cutouts\">"]
        for cutout in polygons {
            let points = cutout.points.map {
                "\(number($0.x * options.size.width)),\(number($0.y * options.size.height))"
            }.joined(separator: " ")
            lines.append(
                "    <polygon points=\"\(points)\" fill=\"#ffffff\" fill-opacity=\"0.65\" stroke=\"#999999\" stroke-dasharray=\"4 3\" stroke-width=\"1\"/>"
            )
        }
        lines.append("  </g>")
        return lines
    }

    private static func walls(project: SurveyProject, options: SurveySVGOptions) -> [String] {
        guard !project.walls.isEmpty else { return [] }
        var lines = ["  <g id=\"walls\">"]
        for wall in project.walls {
            lines.append(
                "    <line x1=\"\(number(wall.x1 * options.size.width))\" y1=\"\(number(wall.y1 * options.size.height))\" x2=\"\(number(wall.x2 * options.size.width))\" y2=\"\(number(wall.y2 * options.size.height))\" stroke=\"#ff9900\" stroke-width=\"2\" stroke-linecap=\"round\"/>"
            )
        }
        lines.append("  </g>")
        return lines
    }

    private static func accessPoints(project: SurveyProject, options: SurveySVGOptions)
        -> [String]
    {
        let accessPoints =
            options.selectedAccessPointID.map { id in
                project.accessPoints.filter { $0.id == id }
            } ?? project.accessPoints
        guard !accessPoints.isEmpty else { return [] }
        var lines = ["  <g id=\"access-points\">"]
        for (index, ap) in accessPoints.enumerated() {
            let x = ap.x * options.size.width
            let y = ap.y * options.size.height
            lines.append(
                "    <circle cx=\"\(number(x))\" cy=\"\(number(y))\" r=\"5\" fill=\"#8e44ad\" stroke=\"#ffffff\" stroke-width=\"1\"/>"
            )
            lines.append(
                "    <text x=\"\(number(x + 7))\" y=\"\(number(y + 4))\" font-family=\"Helvetica\" font-size=\"10\" fill=\"#5b2c6f\">\(escape(ap.displayName(index: index)))</text>"
            )
        }
        lines.append("  </g>")
        return lines
    }

    private static func sampleDots(
        samples: [SurveySample], scale: HeatPalette.Scale, options: SurveySVGOptions
    ) -> [String] {
        guard !samples.isEmpty else { return [] }
        var lines = ["  <g id=\"samples\">"]
        for sample in samples {
            let x = sample.x * options.size.width
            let y = sample.y * options.size.height
            if let value = SurveyHeatLayer.measuredValue(
                sample, layer: options.layer, requirement: options.requirement)
            {
                lines.append(
                    "    <circle cx=\"\(number(x))\" cy=\"\(number(y))\" r=\"3\" fill=\"\(colour(for: value, layer: options.layer, scale: scale))\" stroke=\"#ffffff\" stroke-width=\"0.75\"/>"
                )
            } else {
                lines.append(
                    "    <circle cx=\"\(number(x))\" cy=\"\(number(y))\" r=\"2\" fill=\"none\" stroke=\"#888888\" stroke-width=\"0.75\"/>"
                )
            }
        }
        lines.append("  </g>")
        return lines
    }

    private static func requirementRings(samples: [SurveySample], options: SurveySVGOptions)
        -> [String]
    {
        guard options.requirement.isEnabled,
            let report = SurveyValidator.evaluate(
                samples: samples, requirement: options.requirement),
            !report.failures.isEmpty
        else { return [] }
        var lines = ["  <g id=\"requirement\">"]
        for failure in report.failures {
            lines.append(
                "    <circle cx=\"\(number(failure.x * options.size.width))\" cy=\"\(number(failure.y * options.size.height))\" r=\"7\" fill=\"none\" stroke=\"#d13438\" stroke-width=\"2\"/>"
            )
        }
        lines.append("  </g>")
        return lines
    }

    // MARK: - Values

    static func colour(
        for value: Int, layer: SurveyHeatLayer, scale: HeatPalette.Scale
    ) -> String {
        let rgb: (r: Double, g: Double, b: Double)
        switch layer {
        case .band:
            rgb = HeatPalette.bandRGB(value)
        case .generation:
            rgb = HeatPalette.phyRGB(value)
        default:
            rgb = HeatPalette.rgb(
                Double(value), scale: scale, reversed: !layer.higherIsBetter)
        }
        return hex(rgb)
    }

    static func hex(_ rgb: (r: Double, g: Double, b: Double)) -> String {
        func channel(_ value: Double) -> Int {
            Int((min(max(value, 0), 1) * 255).rounded())
        }
        func part(_ value: Int) -> String {
            let text = String(value, radix: 16)
            return text.count == 1 ? "0" + text : text
        }
        return "#" + part(channel(rgb.r)) + part(channel(rgb.g)) + part(channel(rgb.b))
    }

    static func legend(scale: HeatPalette.Scale, options: SurveySVGOptions) -> String {
        switch options.layer.legendStyle {
        case .bandSwatches:
            return "Band: 2.4 GHz blue · 5 GHz green · 6 GHz purple · other grey"
        case .generationSwatches:
            return "PHY mode: one colour per 802.11 generation (11b to 11be)"
        case .passIssue:
            return "Issues: green = pass · red = fails the requirement"
        case .ramp:
            var text =
                "\(options.layer.title): \(Int(scale.lower)) → \(Int(scale.upper))"
            if !options.layer.unit.isEmpty { text += " \(options.layer.unit)" }
            if options.layer.appliesWallLoss { text += " " + String(localized: "· walls/rooms applied") }
            return text
        }
    }

    static func number(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    static func number(_ value: CGFloat) -> String {
        number(Double(value))
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
