import Foundation
import XCTest

final class SurveySVGExporterTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func project() -> SurveyProject {
        var project = SurveyProject.new(name: "Office")
        project.planWidthMeters = 20
        project.planHeightMeters = 10
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.25, y: 0.5, rssi: -55, ssid: "S", bssid: "B",
                recordedAt: Date(), band: .band5, noiseDbm: -90, generation: .mode11ax),
            SurveySample(
                id: UUID(), x: 0.75, y: 0.5, rssi: -80, ssid: "S", bssid: "B",
                recordedAt: Date(), band: .band5, noiseDbm: -92),
        ]
        project.walls = [SurveyWall.new(x1: 0.5, y1: 0, x2: 0.5, y2: 1)]
        project.obstacles = [
            SurveyObstacle.new(points: [
                SurveyPoint(x: 0.1, y: 0.1), SurveyPoint(x: 0.2, y: 0.1),
                SurveyPoint(x: 0.2, y: 0.2), SurveyPoint(x: 0.1, y: 0.2),
            ])
        ]
        project.accessPoints = [SurveyAccessPoint.new(x: 0.5, y: 0.5)]
        return project
    }

    private func layers(
        _ project: SurveyProject, layer: SurveyHeatLayer = .signal
    ) -> (grid: SurveyHeatGrid, scale: HeatPalette.Scale) {
        let request = SurveyHeatmapRequest(
            columns: 20, rows: 10, cellSize: 10, pixelWidth: 200, pixelHeight: 100,
            samples: project.samples, walls: project.walls,
            obstacles: project.obstacles, accessPoints: project.accessPoints,
            predictiveMode: false, planWidthMeters: 20, planHeightMeters: 10,
            layer: layer)
        let grid = request.build()
        let values = project.samples.compactMap {
            SurveyHeatLayer.measuredValue($0, layer: layer)
        }
        return (grid, layer.scale(from: values))
    }

    func testSVGIsWellFormedAndCarriesEveryVectorGroup() throws {
        let project = project()
        let layers = layers(project)
        let svg = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: nil,
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size))
        let document = try XMLDocument(data: Data(svg.utf8))
        XCTAssertEqual(document.rootElement()?.name, "svg")
        for id in ["heat", "rooms", "walls", "access-points", "samples", "legend"] {
            XCTAssertNotNil(
                try document.nodes(forXPath: "//g[@id='\(id)']").first, "missing \(id)")
        }
        XCTAssertGreaterThan(try document.nodes(forXPath: "//g[@id='heat']/rect").count, 0)
        XCTAssertGreaterThan(try document.nodes(forXPath: "//g[@id='walls']/line").count, 0)
        XCTAssertFalse(svg.contains("<image"))
    }

    func testFloorPlanIsEmbeddedAsADataURI() {
        let project = project()
        let layers = layers(project)
        let svg = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: Data([1, 2, 3]),
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size))
        XCTAssertTrue(svg.contains("href=\"data:image/png;base64,AQID\""))
    }

    func testRequirementRingsAppearOnlyWhenEnabled() throws {
        let project = project()
        let layers = layers(project)
        var requirement = SurveyRequirement()
        requirement.isEnabled = true
        requirement.minRSSI = -60
        let withRequirement = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: nil,
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size, requirement: requirement))
        let document = try XMLDocument(data: Data(withRequirement.utf8))
        XCTAssertGreaterThan(
            try document.nodes(forXPath: "//g[@id='requirement']/circle").count, 0)

        let without = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: nil,
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size))
        XCTAssertFalse(without.contains("id=\"requirement\""))
    }

    func testIssueLayerUsesTheReversedRamp() {
        let scale = HeatPalette.Scale(lower: 0, upper: 1)
        XCTAssertEqual(
            SurveySVGExporter.colour(for: 0, layer: .issues, scale: scale),
            SurveySVGExporter.hex(HeatPalette.interpolate(t: 1)))
        XCTAssertEqual(
            SurveySVGExporter.colour(for: 1, layer: .issues, scale: scale),
            SurveySVGExporter.hex(HeatPalette.interpolate(t: 0)))
        XCTAssertEqual(
            SurveySVGExporter.colour(for: 0, layer: .signal, scale: scale),
            SurveySVGExporter.hex(HeatPalette.interpolate(t: 0)))
    }

    func testLegendNamesTheLayer() {
        let project = project()
        let layers = layers(project)
        let signal = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: nil,
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size))
        XCTAssertTrue(signal.contains("Signal:"))
        XCTAssertTrue(signal.contains(String(localized: "· walls/rooms applied")))

        let phy = SurveySVGExporter.svg(
            project: project, samples: project.samples, floorPlanPNG: nil,
            grid: layers.grid, scale: layers.scale,
            options: SurveySVGOptions(size: size, layer: .generation))
        XCTAssertTrue(phy.contains("PHY mode"))
    }
}
