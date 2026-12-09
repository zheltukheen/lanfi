import SwiftUI

/// Draws the survey plan: grid, heat cells, samples, walls, rooms, cutouts and
/// placed APs. It takes an immutable snapshot of what the canvas shows, so the
/// drawing code cannot quietly read view state that the canvas does not depend
/// on (which is how a redraw could show stale geometry).
struct SurveyPlanRenderer {
    let project: SurveyProject
    let samples: [SurveySample]
    let planWidthMeters: Double
    let planHeightMeters: Double
    let calibrationDb: Double
    let isPredictive: Bool
    let heatLayer: SurveyHeatLayer

    /// Shapes being drawn right now, passed separately because they do not live
    /// in the project until the user finishes them.
    let pendingWallStart: CGPoint?
    let roomPoints: [SurveyPoint]
    let cutoutPoints: [SurveyPoint]
    var zonePoints: [SurveyPoint] = []
    let calibrationPoints: [SurveyPoint]

    /// One-metre grid for hand-drawn plans, with a label every two metres.
    func drawPlanGrid(context: GraphicsContext, rect: CGRect) {
        // The sheet is drawn before the grid: on the dark window a bare grid
        // read as empty space, and it was impossible to tell where the plan
        // ended and where a click would land.
        context.fill(Path(rect), with: .color(Color(nsColor: .controlBackgroundColor)))
        var grid = Path()
        let columns = Int(planWidthMeters.rounded())
        let rows = Int(planHeightMeters.rounded())
        for column in 0...max(1, columns) {
            let x = rect.minX + CGFloat(Double(column) / planWidthMeters) * rect.width
            grid.move(to: CGPoint(x: x, y: rect.minY))
            grid.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in 0...max(1, rows) {
            let y = rect.minY + CGFloat(Double(row) / planHeightMeters) * rect.height
            grid.move(to: CGPoint(x: rect.minX, y: y))
            grid.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        context.stroke(grid, with: .color(ChartStyle.gridColor), lineWidth: 0.5)

        var border = Path(rect)
        border.closeSubpath()
        context.stroke(border, with: .color(.secondary.opacity(0.35)), lineWidth: Theme.Stroke.hairline)

        for column in stride(from: 0, through: columns, by: 2) {
            let x = rect.minX + CGFloat(Double(column) / planWidthMeters) * rect.width
            context.draw(
                Text("\(column) m").font(DesignToken.Typography.annotation).foregroundColor(.secondary),
                at: CGPoint(x: x, y: rect.maxY + 7))
        }
        for row in stride(from: 0, through: rows, by: 2) {
            let y = rect.minY + CGFloat(Double(row) / planHeightMeters) * rect.height
            context.draw(
                Text("\(row) m").font(DesignToken.Typography.annotation).foregroundColor(.secondary),
                at: CGPoint(x: rect.minX - 12, y: y), anchor: .trailing)
        }
    }

    func drawHeatGrid(
        context: GraphicsContext, rect: CGRect, grid: SurveyHeatGrid,
        scale: HeatPalette.Scale, opacity: Double = 0.46,
        confidenceRadiusMeters: Double = SurveyHeatConfidence.radiusMeters
    ) {
        let predicted = isPredictive && !project.accessPoints.isEmpty
        let baseOpacity = opacity * (predicted ? 0.91 : 1)
        // NetSpot-style honesty: in a measured walk a cell with no reading is
        // painted grey, not left looking like part of the floor plan.
        let showUnmeasured = !predicted
        let columns = max(1, grid.columns)
        let rows = max(1, grid.rows)
        // Stretch the cells to the rect instead of assuming the grid divides it:
        // the truncated last column used to leave an unpainted strip.
        let cellSize = SurveyHeatGeometry.cellSize(rect: rect, columns: columns, rows: rows)
        for row in 0..<grid.rows {
            for column in 0..<grid.columns {
                let origin = SurveyHeatGeometry.rect(
                    column: column, row: row, in: rect, columns: columns, rows: rows)
                let cellRect = CGRect(
                    x: origin.minX, y: origin.minY,
                    width: cellSize.width + 0.5, height: cellSize.height + 0.5)
                let center = SurveyHeatGeometry.center(
                    column: column, row: row, columns: columns, rows: rows)
                let nx = CGFloat(center.x)
                let ny = CGFloat(center.y)
                let inCutout = project.cutouts.contains {
                    $0.contains(x: Double(nx), y: Double(ny))
                }
                guard let value = grid.cells[row * grid.columns + column] else {
                    if showUnmeasured, !inCutout {
                        fillUnmeasured(context: context, cellRect: cellRect)
                    }
                    continue
                }
                // Interpolation has no range limit, so one sample used to paint
                // the whole floor as excellent. Fading the confidence with the
                // distance to the nearest real sample keeps the colour where it
                // was measured and leaves the far corners honest and readable.
                let confidence =
                    predicted
                    ? 1
                    : SurveyHeatConfidence.value(
                        x: Double(nx), y: Double(ny), samples: samples,
                        planWidthMeters: planWidthMeters,
                        planHeightMeters: planHeightMeters,
                        radius: confidenceRadiusMeters)
                guard confidence > 0.06 else {
                    if showUnmeasured, !inCutout {
                        fillUnmeasured(context: context, cellRect: cellRect)
                    }
                    continue
                }
                context.fill(
                    Path(cellRect),
                    with: .color(heatColor(value, scale: scale).opacity(baseOpacity * confidence))
                )
            }
        }
    }

    /// The neutral grey of "no measurement here", distinct from every colour on
    /// the dBm ramp.
    private func fillUnmeasured(context: GraphicsContext, cellRect: CGRect) {
        context.fill(Path(cellRect), with: .color(Color.gray.opacity(0.30)))
    }

    func drawAccessPoints(context: GraphicsContext, rect: CGRect) {
        // At low zoom neighbouring APs collapse into one badge instead of a
        // pile of identical dots; zooming in separates them again.
        // 26 screen points in plan metres. The rect already carries the
        // zoom, so a closer view separates neighbouring APs instead of
        // merging them at the same plan distance.
        let separation = 26.0 / max(1.0, Double(rect.width)) * planWidthMeters
        let clusters = SurveyAPClusterer.clusters(
            project.accessPoints, separationMeters: separation,
            planWidthMeters: planWidthMeters, planHeightMeters: planHeightMeters)
        for cluster in clusters {
            let point = CGPoint(
                x: rect.minX + cluster.x * rect.width,
                y: rect.minY + cluster.y * rect.height)
            let radius: CGFloat = cluster.count > 1 ? 9 : 6
            let circle = Path(
                ellipseIn: CGRect(
                    x: point.x - radius, y: point.y - radius,
                    width: radius * 2, height: radius * 2))
            context.fill(circle, with: .color(AppPalette.info))
            context.stroke(circle, with: .color(.white.opacity(0.9)), lineWidth: Theme.Stroke.emphasis)
            if cluster.count > 1 {
                context.draw(
                    Text("\(cluster.count)")
                        .font(Theme.Typography.badge).foregroundColor(.white),
                    at: point)
            }
            // Planning mode names each AP (or the group) above its marker.
            if isPredictive {
                let label =
                    cluster.count > 1
                    ? String(format: String(localized: "%lld APs"), cluster.count)
                    : (project.accessPoints.firstIndex(of: cluster.accessPoints[0]).map {
                        cluster.accessPoints[0].displayName(index: $0)
                    } ?? "AP")
                context.draw(
                    Text(label).font(DesignToken.Typography.micro)
                        .foregroundColor(.primary),
                    at: CGPoint(x: point.x, y: point.y - radius - 6))
            }
        }
    }

    func drawRooms(context: GraphicsContext, rect: CGRect) {
        for obstacle in project.obstacles where obstacle.points.count >= 3 {
            var path = Path()
            for (index, point) in obstacle.points.enumerated() {
                let p = CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
            context.fill(path, with: .color(AppPalette.warning.opacity(0.16)))
            context.stroke(path, with: .color(AppPalette.warning.opacity(0.75)), lineWidth: Theme.Stroke.emphasis)
        }
        if roomPoints.count > 0 {
            var path = Path()
            for (index, point) in roomPoints.enumerated() {
                let p = CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.stroke(path, with: .color(AppPalette.warning), lineWidth: 2)
            for point in roomPoints {
                let p = CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                context.fill(
                    Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)),
                    with: .color(AppPalette.warning))
            }
        }
    }

    /// Named areas: a faint fill, a dashed edge and the name in the middle, so
    /// a zone reads as a label on the plan and not as an obstacle.
    func drawZones(context: GraphicsContext, rect: CGRect) {
        for zone in project.zones where zone.points.count >= 3 {
            var path = Path()
            var centroid = CGPoint.zero
            for (index, point) in zone.points.enumerated() {
                let p = CGPoint(
                    x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
                centroid.x += p.x / CGFloat(zone.points.count)
                centroid.y += p.y / CGFloat(zone.points.count)
            }
            path.closeSubpath()
            context.fill(path, with: .color(AppPalette.info.opacity(0.10)))
            context.stroke(
                path, with: .color(AppPalette.info.opacity(0.75)),
                style: StrokeStyle(lineWidth: 1.2, dash: [6, 3]))
            context.draw(
                Text(zone.name).font(.system(size: 10, weight: .semibold)).foregroundColor(
                    AppPalette.info),
                at: centroid)
        }
        if zonePoints.count > 1 {
            var path = Path()
            for (index, point) in zonePoints.enumerated() {
                let p = CGPoint(
                    x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.stroke(path, with: .color(AppPalette.info), lineWidth: 2)
        }
    }

    func drawCutouts(context: GraphicsContext, rect: CGRect) {
        for cutout in project.cutouts where cutout.points.count >= 3 {
            var path = Path()
            for (index, point) in cutout.points.enumerated() {
                let p = CGPoint(
                    x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
            context.fill(path, with: .color(AppPalette.info.opacity(0.18)))
            context.stroke(
                path, with: .color(AppPalette.info.opacity(0.8)),
                style: StrokeStyle(lineWidth: Theme.Stroke.emphasis, dash: [5, 3]))
        }
        if cutoutPoints.count > 0 {
            var path = Path()
            for (index, point) in cutoutPoints.enumerated() {
                let p = CGPoint(
                    x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
                if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            context.stroke(path, with: .color(AppPalette.info), lineWidth: 2)
        }
    }

    /// Nil means the point has no reading for the painted layer, so the dot
    /// marks where a sample is without claiming a colour for it.
    func drawSample(
        context: GraphicsContext, at point: CGPoint, rssi: Int?,
        scale: HeatPalette.Scale = .standard
    ) {
        let radius: CGFloat = rssi == nil ? 2 : 3
        let circle = Path(
            ellipseIn: CGRect(
                x: point.x - radius, y: point.y - radius,
                width: radius * 2, height: radius * 2))
        guard let rssi else {
            // Hollow: the point exists but this layer has nothing for it.
            context.stroke(
                circle, with: .color(Color.secondary.opacity(0.7)),
                lineWidth: Theme.Stroke.hairline)
            return
        }
        context.fill(circle, with: .color(heatColor(rssi, scale: scale)))
        context.stroke(
            circle, with: .color(.white.opacity(0.8)),
            lineWidth: Theme.Stroke.hairline)
    }

    func drawWalls(context: GraphicsContext, rect: CGRect) {
        for wall in project.walls {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + wall.x1 * rect.width, y: rect.minY + wall.y1 * rect.height))
            path.addLine(
                to: CGPoint(x: rect.minX + wall.x2 * rect.width, y: rect.minY + wall.y2 * rect.height)
            )
            context.stroke(path, with: .color(AppPalette.warning.opacity(0.9)), lineWidth: 2.5)
        }
        if let start = pendingWallStart {
            context.stroke(
                Path(
                    ellipseIn: CGRect(
                        x: rect.minX + start.x * rect.width - 5,
                        y: rect.minY + start.y * rect.height - 5,
                        width: 10, height: 10
                    )),
                with: .color(AppPalette.warning),
                lineWidth: 2
            )
        }
    }

    func drawCalibration(context: GraphicsContext, rect: CGRect) {
        guard calibrationPoints.count == 2 else {
            if let point = calibrationPoints.first {
                let p = CGPoint(
                    x: rect.minX + point.x * rect.width,
                    y: rect.minY + point.y * rect.height)
                context.fill(
                    Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)),
                    with: .color(AppPalette.info))
            }
            return
        }
        let a = calibrationPoints[0]
        let b = calibrationPoints[1]
        let p1 = CGPoint(x: rect.minX + a.x * rect.width, y: rect.minY + a.y * rect.height)
        let p2 = CGPoint(x: rect.minX + b.x * rect.width, y: rect.minY + b.y * rect.height)
        var path = Path()
        path.move(to: p1)
        path.addLine(to: p2)
        context.stroke(path, with: .color(AppPalette.info), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
    }

    func heatColor(
        _ value: Int, scale: HeatPalette.Scale = .standard
    ) -> Color {
        surveyHeatColor(value, layer: heatLayer, scale: scale)
    }
}

/// The heatmap ramp, available to anything that must match the plan (the
/// sample list chips use it). The band layer holds a category, so its cells
/// take one of four fixed colours instead of a position on the dBm ramp.
func surveyHeatColor(
    _ value: Int, layer: SurveyHeatLayer, scale: HeatPalette.Scale = .standard
) -> Color {
    if layer.isCategorical {
        let (r, g, b) =
            layer == .generation ? HeatPalette.phyRGB(value) : HeatPalette.bandRGB(value)
        return Color(red: r, green: g, blue: b)
    }
    let (r, g, b) = HeatPalette.rgb(Double(value), scale: scale)
    return Color(red: r, green: g, blue: b)
}
