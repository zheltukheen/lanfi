import AppKit
import Foundation
import PDFKit

enum SurveyReportExporter {
    static func makePDF(
        project: SurveyProject, image: NSImage?, networkName: String,
        samples: [SurveySample]? = nil, layer: SurveyHeatLayer = .signal,
        predictive: Bool = false, radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        selectedAccessPointID: UUID? = nil, scaleOverride: HeatPalette.Scale? = nil
    ) -> Data {
        let page = NSSize(width: 842, height: 595)  // A4 landscape at 72 dpi
        let view = SurveyReportView(
            frame: NSRect(origin: .zero, size: page),
            project: project,
            image: image,
            networkName: networkName,
            samples: samples ?? project.samples,
            layer: layer,
            predictive: predictive,
            radiusMeters: radiusMeters,
            selectedAccessPointID: selectedAccessPointID,
            scaleOverride: scaleOverride
        )
        return view.dataWithPDF(inside: view.bounds)
    }

    /// One page per band that has points, each with its own scale, legend and
    /// requirement rings. NetSpot reports 2.4/5/6 GHz separately for the same
    /// reason: a blended map hides a weak 6 GHz corner.
    static func makeBandReportPDF(
        project: SurveyProject, image: NSImage?, networkName: String,
        layer: SurveyHeatLayer = .signal, predictive: Bool = false,
        radiusMeters: Double = SurveyHeatConfidence.radiusMeters,
        scaleOverride: HeatPalette.Scale? = nil
    ) -> Data {
        let document = PDFDocument()
        let summaries = SurveyBandComparison.summaries(samples: project.samples)
        for scope in SurveyBandComparison.comparedBands {
            let samples = scope.filter(project.samples)
            guard !samples.isEmpty else { continue }
            let detail = summaries.first { $0.scope == scope }?.detail ?? scope.title
            let data = makePDF(
                project: project, image: image,
                networkName: "\(networkName) · \(scope.title) · \(detail)",
                samples: samples, layer: layer, predictive: predictive,
                radiusMeters: radiusMeters, scaleOverride: scaleOverride)
            guard let pageDocument = PDFDocument(data: data) else { continue }
            for index in 0..<pageDocument.pageCount {
                if let page = pageDocument.page(at: index) {
                    document.insert(page, at: document.pageCount)
                }
            }
        }
        return document.dataRepresentation() ?? Data()
    }

    /// The plan plus an AP-by-AP appendix: which radio wins which part of the
    /// floor, at what mean level, and how much of the plan it covers.
    static func makeAPReportPDF(
        project: SurveyProject, image: NSImage?, networkName: String
    ) -> Data {
        let document = PDFDocument()
        let plan = makePDF(
            project: project, image: image, networkName: networkName,
            predictive: !project.accessPoints.isEmpty)
        appendPages(of: plan, to: document)
        let page = NSSize(width: 842, height: 595)  // A4 landscape at 72 dpi
        let appendix = SurveyAPReportView(
            frame: NSRect(origin: .zero, size: page), project: project,
            networkName: networkName,
            summaries: SurveyAPReport.summaries(project: project))
        if let data = PDFDocument(data: appendix.dataWithPDF(inside: appendix.bounds)) {
            for index in 0..<data.pageCount {
                if let page = data.page(at: index) {
                    document.insert(page, at: document.pageCount)
                }
            }
        }
        return document.dataRepresentation() ?? Data()
    }

    /// The plan plus a per-channel appendix: one row per channel the walk used,
    /// with the points, the average and weakest level and the requirement
    /// failures. Points without a stored channel are counted in a footnote.
    static func makeChannelReportPDF(
        project: SurveyProject, image: NSImage?, networkName: String
    ) -> Data {
        let document = PDFDocument()
        let plan = makePDF(
            project: project, image: image, networkName: networkName)
        appendPages(of: plan, to: document)
        let page = NSSize(width: 842, height: 595)  // A4 landscape at 72 dpi
        let appendix = SurveyChannelReportView(
            frame: NSRect(origin: .zero, size: page), project: project,
            networkName: networkName,
            summaries: SurveyChannelReport.summaries(project: project),
            unrecorded: SurveyChannelReport.unrecordedCount(project: project))
        appendPages(of: appendix.dataWithPDF(inside: appendix.bounds), to: document)
        return document.dataRepresentation() ?? Data()
    }

    private static func appendPages(of data: Data, to document: PDFDocument) {
        guard let source = PDFDocument(data: data) else { return }
        for index in 0..<source.pageCount {
            if let page = source.page(at: index) {
                document.insert(page, at: document.pageCount)
            }
        }
    }

    static func makePortfolioPDF(
        projects: [SurveyProject], images: [UUID: NSImage?], networkName: String
    ) -> Data {
        let document = PDFDocument()
        for project in projects {
            let data = makePDF(project: project, image: images[project.id] ?? nil, networkName: networkName)
            if let pageDocument = PDFDocument(data: data) {
                for index in 0..<pageDocument.pageCount {
                    if let page = pageDocument.page(at: index) {
                        document.insert(page, at: document.pageCount)
                    }
                }
            }
        }
        return document.dataRepresentation() ?? Data()
    }
}

/// The AP-by-AP page: one row per placed radio, ordered by coverage. It prints
/// the same numbers the plan predicts, so the appendix and the map cannot
/// disagree about which AP serves an area.
private final class SurveyAPReportView: NSView {
    private let project: SurveyProject
    private let networkName: String
    private let summaries: [SurveyAPSummary]

    init(
        frame: NSRect, project: SurveyProject, networkName: String,
        summaries: [SurveyAPSummary]
    ) {
        self.project = project
        self.networkName = networkName
        self.summaries = summaries
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()

        "LanFi Site Survey — AP by AP".draw(
            at: NSPoint(x: 28, y: bounds.height - 42),
            withAttributes: [.font: NSFont.boldSystemFont(ofSize: 20), .foregroundColor: NSColor.black])
        let subtitle =
            "\(project.reportTitle ?? project.name) · \(networkName) · "
            + "\(summaries.count) placed APs · threshold \(SurveyHeatLayer.apCountThresholdDbm) dBm"
        subtitle.draw(
            at: NSPoint(x: 28, y: bounds.height - 62),
            withAttributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.darkGray])

        if summaries.isEmpty {
            "Place an access point to see its coverage share.".draw(
                at: NSPoint(x: 28, y: bounds.height - 110),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.gray,
                ])
            return
        }

        let headerY = bounds.height - 100
        let columns: [(String, CGFloat)] = [
            ("Access point", 28), ("Band", 250), ("Channel", 330), ("Tx power", 410),
            ("Coverage", 520), ("Average", 640),
        ]
        let headerAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 9), .foregroundColor: NSColor.darkGray,
        ]
        for (title, x) in columns {
            title.draw(at: NSPoint(x: x, y: headerY), withAttributes: headerAttributes)
        }
        NSColor.lightGray.setStroke()
        let rule = NSBezierPath()
        rule.move(to: NSPoint(x: 28, y: headerY - 6))
        rule.line(to: NSPoint(x: bounds.width - 28, y: headerY - 6))
        rule.lineWidth = 0.5
        rule.stroke()

        let rowAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.black,
        ]
        let maxRows = 16
        for (index, summary) in summaries.prefix(maxRows).enumerated() {
            let y = headerY - 24 - CGFloat(index) * 20
            let values = [
                summary.name, summary.band, "\(summary.channel)", summary.txPowerText,
                summary.coverageText, summary.averageText,
            ]
            for ((_, x), value) in zip(columns, values) {
                value.draw(at: NSPoint(x: x, y: y), withAttributes: rowAttributes)
            }
        }
        if summaries.count > maxRows {
            "… and \(summaries.count - maxRows) more".draw(
                at: NSPoint(x: 28, y: headerY - 24 - CGFloat(maxRows) * 20),
                withAttributes: rowAttributes)
        }

        let note =
            "Coverage is the share of the plan where this AP is the strongest radio at or above "
            + "the threshold. Average is the mean predicted level in those cells."
        note.draw(
            at: NSPoint(x: 28, y: 40),
            withAttributes: [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor.darkGray])
    }
}

/// The per-channel page: one row per channel the walk used. It answers which
/// channel the building should prefer with measured points, not with a per-band
/// average that mixes a quiet 36 with a busy 149.
private final class SurveyChannelReportView: NSView {
    private let project: SurveyProject
    private let networkName: String
    private let summaries: [SurveyChannelSummary]
    private let unrecorded: Int

    init(
        frame: NSRect, project: SurveyProject, networkName: String,
        summaries: [SurveyChannelSummary], unrecorded: Int
    ) {
        self.project = project
        self.networkName = networkName
        self.summaries = summaries
        self.unrecorded = unrecorded
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()

        "LanFi Site Survey — Channels".draw(
            at: NSPoint(x: 28, y: bounds.height - 42),
            withAttributes: [.font: NSFont.boldSystemFont(ofSize: 20), .foregroundColor: NSColor.black])
        let subtitle =
            "\(project.reportTitle ?? project.name) · \(networkName) · "
            + "\(summaries.count) channels · \(project.samples.count) points"
        subtitle.draw(
            at: NSPoint(x: 28, y: bounds.height - 62),
            withAttributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.darkGray])

        if summaries.isEmpty {
            "Record survey points with a channel to compare them.".draw(
                at: NSPoint(x: 28, y: bounds.height - 110),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.gray,
                ])
            return
        }

        let headerY = bounds.height - 100
        let columns: [(String, CGFloat)] = [
            ("Channel", 28), ("Band", 150), ("Points", 250), ("Average", 340),
            ("Weakest", 450), ("Failing", 560), ("Load", 660),
        ]
        let headerAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 9), .foregroundColor: NSColor.darkGray,
        ]
        for (title, x) in columns {
            title.draw(at: NSPoint(x: x, y: headerY), withAttributes: headerAttributes)
        }
        NSColor.lightGray.setStroke()
        let rule = NSBezierPath()
        rule.move(to: NSPoint(x: 28, y: headerY - 6))
        rule.line(to: NSPoint(x: bounds.width - 28, y: headerY - 6))
        rule.lineWidth = 0.5
        rule.stroke()

        let rowAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.black,
        ]
        let maxRows = 16
        for (index, summary) in summaries.prefix(maxRows).enumerated() {
            let y = headerY - 24 - CGFloat(index) * 20
            let values = [
                "\(summary.channel)", summary.bandTitle, "\(summary.sampleCount)",
                summary.averageRSSI.map { "\($0) dBm" } ?? "—",
                summary.weakestRSSI.map { "\($0) dBm" } ?? "—",
                "\(summary.failingCount)",
                summary.averageUtilization.map { "\($0) %" } ?? "—",
            ]
            for ((_, x), value) in zip(columns, values) {
                value.draw(at: NSPoint(x: x, y: y), withAttributes: rowAttributes)
            }
        }
        if summaries.count > maxRows {
            "… and \(summaries.count - maxRows) more".draw(
                at: NSPoint(x: 28, y: headerY - 24 - CGFloat(maxRows) * 20),
                withAttributes: rowAttributes)
        }

        var note =
            "Average and weakest are the measured serving level per channel. Failing counts points "
            + "outside the survey requirement. Load is the estimated airtime taken by other radios "
            + "on the channel."
        if unrecorded > 0 {
            note += " Points without a stored channel: \(unrecorded)."
        }
        note.draw(
            at: NSPoint(x: 28, y: 40),
            withAttributes: [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor.darkGray])
    }
}

/// The printed page is a second reader of the same heatmap: it builds the grid
/// with `SurveyHeatmapRequest`, resolves the scale with the same layer rule and
/// fades confidence with the same constant, so the PDF cannot show a different
/// map than the screen.
private final class SurveyReportView: NSView {
    let project: SurveyProject
    let image: NSImage?
    let networkName: String
    let samples: [SurveySample]
    let heatLayer: SurveyHeatLayer
    let predictive: Bool
    let radiusMeters: Double
    let selectedAccessPointID: UUID?
    let scaleOverride: HeatPalette.Scale?

    init(
        frame: NSRect, project: SurveyProject, image: NSImage?, networkName: String,
        samples: [SurveySample], layer: SurveyHeatLayer, predictive: Bool,
        radiusMeters: Double, selectedAccessPointID: UUID?,
        scaleOverride: HeatPalette.Scale?
    ) {
        self.project = project
        self.image = image
        self.networkName = networkName
        self.samples = samples
        self.heatLayer = layer
        self.predictive = predictive
        self.radiusMeters = radiusMeters
        self.selectedAccessPointID = selectedAccessPointID
        self.scaleOverride = scaleOverride
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    /// Plan scale in metres, shared by the request and the confidence rule.
    private var planMeters: (width: Double, height: Double) {
        project.planMeters(
            imageAspectRatio: image.flatMap {
                $0.size.width > 0 ? Double($0.size.height / $0.size.width) : nil
            })
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()

        let title = "LanFi · \(String(localized: "Site Survey")) — \(project.reportTitle ?? project.name)"
        title.draw(
            at: NSPoint(x: 28, y: bounds.height - 42),
            withAttributes: [
                .font: NSFont.boldSystemFont(ofSize: 20),
                .foregroundColor: NSColor.black,
            ]
        )
        let scope = String(
            format: String(localized: "%lld samples, %lld walls, %@"),
            samples.count, project.walls.count, networkName)
        let source = predictive ? String(localized: "Predictive") : String(localized: "Measured")
        let subtitle = [
            project.name, source, heatLayer.title, scope,
            project.updatedAt.formatted(date: .abbreviated, time: .shortened),
        ].joined(separator: " · ")
        subtitle.draw(
            at: NSPoint(x: 28, y: bounds.height - 62),
            withAttributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.darkGray]
        )

        let planRect = NSRect(x: 28, y: 72, width: bounds.width - 56, height: bounds.height - 150)
        let blank = image == nil && project.imageFileName == nil && project.planWidthMeters != nil
        let size = image?.size ?? (blank ? CGSize(width: planMeters.width, height: planMeters.height) : nil)
        let fitted = SurveyHeatGeometry.fittedRect(imageSize: size, in: planRect)
        if let image {
            image.draw(
                in: fitted, from: .zero, operation: .copy, fraction: 1, respectFlipped: true,
                hints: nil)
        } else {
            NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
            fitted.fill()
            if blank {
                let grid = NSBezierPath()
                for col in 0...min(200, Int(planMeters.width)) {
                    let x = fitted.minX + fitted.width * Double(col) / planMeters.width
                    grid.move(to: NSPoint(x: x, y: fitted.minY))
                    grid.line(to: NSPoint(x: x, y: fitted.maxY))
                }
                for row in 0...min(200, Int(planMeters.height)) {
                    let y = fitted.minY + fitted.height * Double(row) / planMeters.height
                    grid.move(to: NSPoint(x: fitted.minX, y: y))
                    grid.line(to: NSPoint(x: fitted.maxX, y: y))
                }
                NSColor.lightGray.setStroke()
                grid.lineWidth = 0.4
                grid.stroke()
                String(format: "%.1f × %.1f m", planMeters.width, planMeters.height).draw(
                    at: NSPoint(x: fitted.minX, y: fitted.maxY + 2),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.darkGray])
            } else {
                String(localized: "No floor plan loaded").draw(
                    at: NSPoint(x: planRect.midX - 40, y: planRect.midY),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.gray]
                )
            }
        }

        let grid = makeGrid(in: fitted)
        let scale = resolvedScale(grid: grid)
        drawHeatmap(in: fitted, grid: grid, scale: scale)
        drawWalls(in: fitted)
        drawObstacles(in: fitted)
        drawAccessPoints(in: fitted)
        drawSamples(in: fitted, scale: scale)

        // G9: the verdict is the reason the report exists — it sits directly
        // above the notes, in the same band, so it is never cropped.
        if project.requirement.isEnabled,
            let validation = SurveyValidator.evaluate(
                samples: samples, requirement: project.requirement)
        {
            var line =
                "Requirement: \(project.requirement.summary) — \(validation.reportLine)"
            let zones = SurveyZoneReport.passingCount(project: project)
            if zones.total > 0 {
                // One number for the floor is not enough for a handover: a floor
                // can pass overall while one named area fails.
                line += " · zones \(zones.passing)/\(zones.total) pass"
            }
            line.draw(
                at: NSPoint(x: 28, y: 66),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 8, weight: .medium),
                    .foregroundColor: validation.isPassing ? NSColor.systemGreen : NSColor.systemRed,
                ])
            for failure in validation.failures {
                drawFailureRing(failure, in: fitted)
            }
        }

        if let notes = project.reportNotes, !notes.isEmpty {
            notes.draw(
                at: NSPoint(x: 28, y: 54),
                withAttributes: [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor.darkGray]
            )
        }
        legend(scale: scale).draw(
            at: NSPoint(x: 28, y: 42),
            withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.darkGray]
        )
    }

    // MARK: - Heatmap

    private func makeGrid(in rect: NSRect) -> SurveyHeatGrid {
        let cell: CGFloat = 6
        let columns = max(1, Int(rect.width / cell))
        let rows = max(1, Int(rect.height / cell))
        let request = SurveyHeatmapRequest(
            columns: columns,
            rows: rows,
            cellSize: Double(cell),
            pixelWidth: Double(rect.width),
            pixelHeight: Double(rect.height),
            samples: samples,
            walls: project.walls,
            obstacles: project.obstacles,
            accessPoints: project.accessPoints,
            predictiveMode: predictive,
            planWidthMeters: planMeters.width,
            planHeightMeters: planMeters.height,
            calibrationDb: SurveyCalibrationCalculator.compute(project: project)?.offsetDb ?? 0,
            cutouts: project.cutouts,
            layer: heatLayer,
            throughputCurve: SurveyThroughputCurve.build(from: samples),
            requirement: project.requirement,
            selectedAccessPointID: selectedAccessPointID
        )
        return request.build()
    }

    private func resolvedScale(grid: SurveyHeatGrid) -> HeatPalette.Scale {
        if let scaleOverride { return scaleOverride }
        let values =
            predictive
            ? grid.cells.compactMap { $0 }
            : samples.compactMap {
                SurveyHeatLayer.measuredValue(
                    $0, layer: heatLayer, requirement: project.requirement)
            }
        return heatLayer.scale(from: values)
    }

    private func drawHeatmap(
        in rect: NSRect, grid: SurveyHeatGrid, scale: HeatPalette.Scale
    ) {
        let columns = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let xStep = rect.width / CGFloat(columns)
        let yStep = rect.height / CGFloat(rows)
        let showUnmeasured = !predictive
        for row in 0..<grid.rows {
            for column in 0..<grid.columns {
                let cellRect = NSRect(
                    x: rect.minX + CGFloat(column) * xStep,
                    y: rect.maxY - CGFloat(row + 1) * yStep,
                    width: xStep + 0.5, height: yStep + 0.5)
                let nx = (Double(column) + 0.5) / Double(columns)
                let ny = (Double(row) + 0.5) / Double(rows)
                if project.cutouts.contains(where: { $0.contains(x: nx, y: ny) }) {
                    continue
                }
                guard let value = grid.cells[row * grid.columns + column] else {
                    if showUnmeasured {
                        NSColor.gray.withAlphaComponent(0.30).setFill()
                        cellRect.fill()
                    }
                    continue
                }
                let confidence =
                    predictive
                    ? 1
                    : SurveyHeatConfidence.value(
                        x: nx, y: ny, samples: samples,
                        planWidthMeters: planMeters.width,
                        planHeightMeters: planMeters.height,
                        radius: radiusMeters)
                guard confidence > 0.06 else {
                    if showUnmeasured {
                        NSColor.gray.withAlphaComponent(0.30).setFill()
                        cellRect.fill()
                    }
                    continue
                }
                color(for: value, scale: scale).withAlphaComponent(0.48 * confidence).setFill()
                cellRect.fill()
            }
        }
    }

    private func drawSamples(in rect: NSRect, scale: HeatPalette.Scale) {
        for sample in samples {
            let point = NSPoint(
                x: rect.minX + sample.x * rect.width,
                y: rect.minY + (1 - sample.y) * rect.height
            )
            let value = SurveyHeatLayer.measuredValue(
                sample, layer: heatLayer, requirement: project.requirement)
            let dot = NSBezierPath(
                ovalIn: NSRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
            if let value {
                color(for: value, scale: scale).setFill()
                dot.fill()
            } else {
                NSColor.secondaryLabelColor.setStroke()
                dot.lineWidth = 0.75
                dot.stroke()
            }
        }
    }

    private func drawFailureRing(_ failure: SurveyValidationReport.Failure, in rect: NSRect) {
        let point = NSPoint(
            x: rect.minX + failure.x * rect.width,
            y: rect.minY + (1 - failure.y) * rect.height)
        let ring = NSBezierPath(
            ovalIn: NSRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12))
        NSColor.systemRed.setStroke()
        ring.lineWidth = 1.5
        ring.stroke()
    }

    private func legend(scale: HeatPalette.Scale) -> String {
        switch heatLayer.legendStyle {
        case .bandSwatches:
            return "Band: 2.4 GHz blue · 5 GHz green · 6 GHz purple · other grey"
        case .generationSwatches:
            return "PHY mode: one colour per 802.11 generation (11b to 11be)"
        case .passIssue:
            return "Issues: green = pass · red = fails the requirement"
        case .ramp:
            var line = "\(heatLayer.title): \(Int(scale.lower)) → \(Int(scale.upper))"
            if !heatLayer.unit.isEmpty { line += " \(heatLayer.unit)" }
            if heatLayer.appliesWallLoss { line += " " + String(localized: "· walls/rooms applied") }
            return line
        }
    }

    private func color(for value: Int, scale: HeatPalette.Scale) -> NSColor {
        if heatLayer.isCategorical {
            let (r, g, b) =
                heatLayer == .generation ? HeatPalette.phyRGB(value) : HeatPalette.bandRGB(value)
            return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
        }
        let (r, g, b) = HeatPalette.rgb(
            Double(value), scale: scale, reversed: !heatLayer.higherIsBetter)
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
    }

    // MARK: - Plan furniture

    private func drawWalls(in rect: NSRect) {
        NSColor.orange.setStroke()
        for wall in project.walls {
            let path = NSBezierPath()
            path.move(
                to: NSPoint(
                    x: rect.minX + wall.x1 * rect.width,
                    y: rect.minY + (1 - wall.y1) * rect.height
                ))
            path.line(
                to: NSPoint(
                    x: rect.minX + wall.x2 * rect.width,
                    y: rect.minY + (1 - wall.y2) * rect.height
                ))
            path.lineWidth = 2
            path.stroke()
        }
    }

    private func drawAccessPoints(in rect: NSRect) {
        for ap in project.accessPoints {
            let p = NSPoint(x: rect.minX + ap.x * rect.width, y: rect.minY + (1 - ap.y) * rect.height)
            NSColor.systemPurple.setFill()
            NSBezierPath(ovalIn: NSRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)).fill()
            NSColor.white.setStroke()
            let border = NSBezierPath(ovalIn: NSRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            border.lineWidth = 1
            border.stroke()
        }
    }

    private func drawObstacles(in rect: NSRect) {
        for obstacle in project.obstacles where obstacle.points.count >= 3 {
            let path = NSBezierPath()
            for (index, point) in obstacle.points.enumerated() {
                let p = NSPoint(
                    x: rect.minX + point.x * rect.width,
                    y: rect.minY + (1 - point.y) * rect.height
                )
                if index == 0 { path.move(to: p) } else { path.line(to: p) }
            }
            path.close()
            NSColor.orange.withAlphaComponent(0.16).setFill()
            path.fill()
            NSColor.orange.withAlphaComponent(0.7).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }
}
